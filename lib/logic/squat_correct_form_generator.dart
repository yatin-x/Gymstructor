import 'dart:math' as math;
import 'dart:ui';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../ml/angle_calculator.dart';
import 'exercise_type.dart';
import 'pose_correction.dart';
import 'skeleton_generation.dart';

class SquatCorrectFormSkeletonGenerator implements CorrectFormSkeletonGenerator {
  const SquatCorrectFormSkeletonGenerator();

  @override
  Future<PoseCorrection> generate(SkeletonGenerationRequest request) async {
    if (request.exercise != ExerciseType.squat) {
      return const PoseCorrection.none();
    }

    final pose = request.pose;
    final features = request.features;
    final phase = request.phase;

    final baseLandmarks = _landmarkOffsets(pose);
    if (baseLandmarks.isEmpty) {
      return const PoseCorrection.none();
    }

    final correctedLandmarks = _generateIdealSquatPose(
      baseLandmarks,
      features,
      phase,
    );

    final issues = _detectFormIssues(features, phase);

    if (issues.isEmpty) {
      return const PoseCorrection.none();
    }

    return PoseCorrection(
      correctedLandmarks: Map.unmodifiable(correctedLandmarks),
      issues: List.unmodifiable(issues),
    );
  }

  Map<PoseLandmarkType, Offset> _generateIdealSquatPose(
    Map<PoseLandmarkType, Offset> base,
    PoseFeatures features,
    String phase,
  ) {
    final pose = _copyLandmarks(base);

    final leftAnkle = pose[PoseLandmarkType.leftAnkle];
    final rightAnkle = pose[PoseLandmarkType.rightAnkle];
    final leftHip = pose[PoseLandmarkType.leftHip];
    final rightHip = pose[PoseLandmarkType.rightHip];
    final leftShoulder = pose[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose[PoseLandmarkType.rightShoulder];

    if (leftAnkle == null ||
        rightAnkle == null ||
        leftHip == null ||
        rightHip == null ||
        leftShoulder == null ||
        rightShoulder == null) {
      return pose;
    }

    final ankleMid = _mid(leftAnkle, rightAnkle);
    final hipMid = _mid(leftHip, rightHip);
    final shoulderMid = _mid(leftShoulder, rightShoulder);
    final legLength =
        ((_distance(leftHip, leftAnkle) + _distance(rightHip, rightAnkle)) /
                2.0)
            .clamp(1.0, 4000.0);
    final torsoLength = _distance(hipMid, shoulderMid).clamp(1.0, 4000.0);
    final sideBias = shoulderMid.dx >= hipMid.dx ? 1.0 : -1.0;

    // Determine progress based on phase and knee angle
    final progress = _phaseToProgress(phase, features.avgKneeAngle);

    // Ideal squat parameters
    const topHipDropRatio = 0.88;
    const bottomHipDropRatio = 0.58;
    const topSpineAngle = 8.0;
    const bottomSpineAngle = 20.0;
    const topKneeTrack = 0.28;
    const bottomKneeTrack = 0.72;
    const topKneeDepth = 0.48;
    const bottomKneeDepth = 0.58;

    final hipDrop = _lerpDouble(
      legLength * topHipDropRatio,
      legLength * bottomHipDropRatio,
      progress,
    );
    final hipForward = legLength * _lerpDouble(0.0, 0.03, progress) * sideBias;
    final targetHipMid = Offset(ankleMid.dx + hipForward, ankleMid.dy - hipDrop);

    final spineAngleDeg = _lerpDouble(topSpineAngle, bottomSpineAngle, progress);
    final spineAngle = spineAngleDeg * math.pi / 180.0;
    final targetShoulderMid = targetHipMid +
        Offset(
          math.sin(spineAngle) * torsoLength * sideBias,
          -math.cos(spineAngle) * torsoLength,
        );

    final hipOffsetLeft = leftHip - hipMid;
    final hipOffsetRight = rightHip - hipMid;
    final shoulderOffsetLeft = leftShoulder - shoulderMid;
    final shoulderOffsetRight = rightShoulder - shoulderMid;

    pose[PoseLandmarkType.leftHip] = targetHipMid + hipOffsetLeft;
    pose[PoseLandmarkType.rightHip] = targetHipMid + hipOffsetRight;
    pose[PoseLandmarkType.leftShoulder] =
        targetShoulderMid + shoulderOffsetLeft;
    pose[PoseLandmarkType.rightShoulder] =
        targetShoulderMid + shoulderOffsetRight;

    // Solve legs with ideal knee tracking
    _solveSquatLeg(
      pose,
      side: _LegSide.left,
      kneeTrackWeight: _lerpDouble(topKneeTrack, bottomKneeTrack, progress),
      kneeDepthWeight: _lerpDouble(topKneeDepth, bottomKneeDepth, progress),
    );
    _solveSquatLeg(
      pose,
      side: _LegSide.right,
      kneeTrackWeight: _lerpDouble(topKneeTrack, bottomKneeTrack, progress),
      kneeDepthWeight: _lerpDouble(topKneeDepth, bottomKneeDepth, progress),
    );

    // Align arms with torso
    _alignArmsWithTorso(
      pose,
      base,
      armRaiseWeight: _lerpDouble(0.0, 0.06, progress),
    );

    return pose;
  }

  double _phaseToProgress(String phase, double kneeAngle) {
    if (phase.contains('down') || phase == 'down') {
      // Infer progress from knee angle for down phase
      // 175 degrees = 0.0 (standing), 90 degrees = 1.0 (bottom)
      final clampedAngle = kneeAngle.clamp(90.0, 175.0);
      return 1.0 - (clampedAngle - 90.0) / (175.0 - 90.0);
    } else if (phase.contains('up') || phase == 'up') {
      // Infer progress from knee angle for up phase
      // 90 degrees = 1.0 (bottom), 175 degrees = 0.0 (standing)
      final clampedAngle = kneeAngle.clamp(90.0, 175.0);
      return (175.0 - clampedAngle) / (175.0 - 90.0);
    }
    // Unknown phase: infer from knee angle
    final clampedAngle = kneeAngle.clamp(90.0, 175.0);
    if (clampedAngle < 130.0) {
      return 1.0 - (clampedAngle - 90.0) / (175.0 - 90.0);
    } else {
      return (175.0 - clampedAngle) / (175.0 - 90.0);
    }
  }

  List<PoseCorrectionIssue> _detectFormIssues(
    PoseFeatures features,
    String phase,
  ) {
    final issues = <PoseCorrectionIssue>[];

    // Check spine angle (chest should stay tall)
    if (features.spineAngle > 35.0) {
      issues.add(const PoseCorrectionIssue(
        message: 'Keep chest tall',
        joints: [
          PoseLandmarkType.leftShoulder,
          PoseLandmarkType.rightShoulder,
          PoseLandmarkType.leftHip,
          PoseLandmarkType.rightHip,
        ],
      ));
    }

    // Check knee symmetry
    if (features.kneeSymmetry > 18.0) {
      issues.add(const PoseCorrectionIssue(
        message: 'Balance both knees',
        joints: [
          PoseLandmarkType.leftKnee,
          PoseLandmarkType.rightKnee,
        ],
      ));
    }

    // Check depth in down phase
    if ((phase.contains('down') || phase == 'down') &&
        features.avgKneeAngle > 105.0) {
      issues.add(const PoseCorrectionIssue(
        message: 'Drop hips lower',
        joints: [
          PoseLandmarkType.leftHip,
          PoseLandmarkType.rightHip,
          PoseLandmarkType.leftKnee,
          PoseLandmarkType.rightKnee,
        ],
      ));
    }

    return issues;
  }

  void _solveSquatLeg(
    Map<PoseLandmarkType, Offset> pose, {
    required _LegSide side,
    required double kneeTrackWeight,
    required double kneeDepthWeight,
  }) {
    final hipType = side == _LegSide.left
        ? PoseLandmarkType.leftHip
        : PoseLandmarkType.rightHip;
    final kneeType = side == _LegSide.left
        ? PoseLandmarkType.leftKnee
        : PoseLandmarkType.rightKnee;
    final ankleType = side == _LegSide.left
        ? PoseLandmarkType.leftAnkle
        : PoseLandmarkType.rightAnkle;

    final hip = pose[hipType];
    final knee = pose[kneeType];
    final ankle = pose[ankleType];
    if (hip == null || knee == null || ankle == null) {
      return;
    }

    final thigh = _distance(hip, knee);
    final shin = _distance(knee, ankle);
    final hint = Offset(
      _lerpDouble(knee.dx, ankle.dx, kneeTrackWeight),
      _lerpDouble(
        knee.dy,
        _lerpDouble(hip.dy, ankle.dy, kneeDepthWeight),
        0.85,
      ),
    );

    final solved = _solveIntermediateJoint(
      root: hip,
      end: ankle,
      rootToJointLength: thigh,
      jointToEndLength: shin,
      hint: hint,
    );
    if (solved != null) {
      pose[kneeType] = solved;
    }
  }

  void _alignArmsWithTorso(
    Map<PoseLandmarkType, Offset> pose,
    Map<PoseLandmarkType, Offset> base, {
    required double armRaiseWeight,
  }) {
    for (final side in [_ArmSide.left, _ArmSide.right]) {
      final shoulderType = side == _ArmSide.left
          ? PoseLandmarkType.leftShoulder
          : PoseLandmarkType.rightShoulder;
      final elbowType = side == _ArmSide.left
          ? PoseLandmarkType.leftElbow
          : PoseLandmarkType.rightElbow;
      final wristType = side == _ArmSide.left
          ? PoseLandmarkType.leftWrist
          : PoseLandmarkType.rightWrist;
      final shoulder = pose[shoulderType];
      final baseElbow = base[elbowType];
      final baseWrist = base[wristType];
      if (shoulder == null || baseElbow == null || baseWrist == null) {
        continue;
      }

      final elbowFromShoulder = baseElbow - (base[shoulderType] ?? shoulder);
      final wristFromElbow = baseWrist - baseElbow;
      final raise = Offset(0, -elbowFromShoulder.distance * armRaiseWeight);
      final elbow = shoulder + elbowFromShoulder + raise;
      final wrist = elbow + wristFromElbow + raise * 0.5;
      pose[elbowType] = elbow;
      pose[wristType] = wrist;
    }
  }

  Offset? _solveIntermediateJoint({
    required Offset root,
    required Offset end,
    required double rootToJointLength,
    required double jointToEndLength,
    required Offset hint,
  }) {
    final rootToEnd = end - root;
    var d = rootToEnd.distance;
    if (d < 1e-4) {
      d = 1e-4;
    }

    final maxReach = rootToJointLength + jointToEndLength - 1e-4;
    final minReach = (rootToJointLength - jointToEndLength).abs() + 1e-4;
    final clampedD = d.clamp(minReach, maxReach);

    final direction = rootToEnd / d;
    final a = (rootToJointLength * rootToJointLength -
            jointToEndLength * jointToEndLength +
            clampedD * clampedD) /
        (2.0 * clampedD);
    final hSq = math.max(rootToJointLength * rootToJointLength - a * a, 0.0);
    final h = math.sqrt(hSq);
    final basePoint = root + direction * a;

    final perp = Offset(-direction.dy, direction.dx);
    final candidateA = basePoint + perp * h;
    final candidateB = basePoint - perp * h;
    return _distance(candidateA, hint) < _distance(candidateB, hint)
        ? candidateA
        : candidateB;
  }

  Map<PoseLandmarkType, Offset> _landmarkOffsets(Pose pose) {
    final points = <PoseLandmarkType, Offset>{};
    for (final entry in pose.landmarks.entries) {
      if (entry.value.likelihood >= 0.25) {
        points[entry.key] = Offset(entry.value.x, entry.value.y);
      }
    }
    return points;
  }

  Map<PoseLandmarkType, Offset> _copyLandmarks(
    Map<PoseLandmarkType, Offset> source,
  ) {
    return Map<PoseLandmarkType, Offset>.from(source);
  }

  Offset _mid(Offset a, Offset b) =>
      Offset((a.dx + b.dx) / 2.0, (a.dy + b.dy) / 2.0);

  double _distance(Offset a, Offset b) => (a - b).distance;

  double _lerpDouble(double a, double b, double t) => a + (b - a) * t;
}

enum _LegSide { left, right }

enum _ArmSide { left, right }
