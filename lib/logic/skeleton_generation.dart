import 'dart:math' as math;
import 'dart:ui';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../ml/angle_calculator.dart';
import 'exercise_type.dart';
import 'pose_correction.dart';

class SkeletonGenerationRequest {
  const SkeletonGenerationRequest({
    required this.exercise,
    required this.pose,
    required this.features,
    required this.phase,
  });

  final ExerciseType exercise;
  final Pose pose;
  final PoseFeatures features;
  final String phase;
}

abstract class CorrectFormSkeletonGenerator {
  Future<PoseCorrection> generate(SkeletonGenerationRequest request);
}

class LocalCorrectFormSkeletonGenerator
    implements CorrectFormSkeletonGenerator {
  const LocalCorrectFormSkeletonGenerator({
    this.corrector = const PoseCorrector(),
  });

  final PoseCorrector corrector;

  @override
  Future<PoseCorrection> generate(SkeletonGenerationRequest request) async {
    return corrector.evaluate(
      exercise: request.exercise,
      pose: request.pose,
      features: request.features,
      phase: request.phase,
    );
  }
}

class CorrectFormSkeletonVideo {
  const CorrectFormSkeletonVideo({
    required this.frames,
    required this.frameInterval,
  });

  final List<Map<PoseLandmarkType, Offset>> frames;
  final Duration frameInterval;

  bool get isEmpty => frames.isEmpty;
}

class CorrectFormSkeletonVideoRequest {
  const CorrectFormSkeletonVideoRequest({
    required this.exercise,
    required this.userLandmarks,
    this.phase = 'unknown',
  });

  final ExerciseType exercise;
  final Map<PoseLandmarkType, Offset> userLandmarks;
  final String phase;
}

abstract class CorrectFormSkeletonVideoGenerator {
  Future<CorrectFormSkeletonVideo> generate(
      CorrectFormSkeletonVideoRequest request);
}

class LocalCorrectFormSkeletonVideoGenerator
    implements CorrectFormSkeletonVideoGenerator {
  const LocalCorrectFormSkeletonVideoGenerator({
    this.frameInterval = const Duration(milliseconds: 33),
    this.leadInFrames = 4,
  });

  final Duration frameInterval;
  final int leadInFrames;

  static const _squatProfile = _ExerciseMotionProfile(
    downFrames: 14,
    holdFrames: 3,
    upFrames: 10,
    squatTopHipShift: -0.09,
    squatBottomHipShift: 0.09,
    squatTopSpineAngle: 8,
    squatBottomSpineAngle: 20,
    squatKneeTrackStart: 0.28,
    squatKneeTrackEnd: 0.72,
    squatKneeDepthStart: 0.48,
    squatKneeDepthEnd: 0.58,
  );

  static const _pushupProfile = _ExerciseMotionProfile(
    downFrames: 12,
    holdFrames: 2,
    upFrames: 10,
    pushupChestDrop: 0.18,
    pushupWristDrop: 0.03,
    pushupElbowBendStart: 0.22,
    pushupElbowBendEnd: 0.82,
  );

  static const _deadliftProfile = _ExerciseMotionProfile(
    downFrames: 14,
    holdFrames: 2,
    upFrames: 12,
    deadliftHipBack: 0.24,
    deadliftHipTopShift: -0.05,
    deadliftHipBottomShift: 0.09,
    deadliftTopSpineAngle: 12,
    deadliftBottomSpineAngle: 34,
    deadliftKneeForwardStart: 0.2,
    deadliftKneeForwardEnd: 0.34,
    deadliftKneeDepthStart: 0.46,
    deadliftKneeDepthEnd: 0.5,
  );

  @override
  Future<CorrectFormSkeletonVideo> generate(
    CorrectFormSkeletonVideoRequest request,
  ) async {
    final base = _copyLandmarks(request.userLandmarks);
    if (base.isEmpty) {
      return CorrectFormSkeletonVideo(
          frames: const [], frameInterval: frameInterval);
    }

    if (request.exercise == ExerciseType.squat) {
      return _generateSquatVideo(base);
    }

    final profile = _profileFor(request.exercise);

    return _generateGenericVideo(request.exercise, base, profile);
  }

  Future<CorrectFormSkeletonVideo> _generateSquatVideo(
    Map<PoseLandmarkType, Offset> base,
  ) async {
    const profile = _squatProfile;
    final startPose = _buildCanonicalSquatPose(base, 0.0, profile);
    final bottomPose = _buildCanonicalSquatPose(base, 1.0, profile);
    final frames = <Map<PoseLandmarkType, Offset>>[];
    if (leadInFrames > 1) {
      final leadIn = _interpolatePoseSequence(base, startPose, leadInFrames);
      if (leadIn.isNotEmpty) {
        frames.addAll(leadIn.take(leadIn.length - 1));
      }
    }

    frames.addAll(
      _interpolatePoseSequence(startPose, bottomPose, profile.downFrames),
    );

    for (var i = 0; i < profile.holdFrames; i++) {
      frames.add(_copyLandmarks(bottomPose));
    }

    final upSequence = _interpolatePoseSequence(
      bottomPose,
      startPose,
      profile.upFrames,
    );
    if (upSequence.isNotEmpty) {
      frames.addAll(upSequence.skip(1));
    }

    return CorrectFormSkeletonVideo(
      frames: List.unmodifiable(frames),
      frameInterval: frameInterval,
    );
  }

  Future<CorrectFormSkeletonVideo> _generateGenericVideo(
    ExerciseType exercise,
    Map<PoseLandmarkType, Offset> base,
    _ExerciseMotionProfile profile,
  ) async {
    final startPose = _startPose(exercise, base, profile);
    final bottomPose = _bottomPose(exercise, base, profile);

    final frames = <Map<PoseLandmarkType, Offset>>[];
    if (leadInFrames > 1) {
      final leadIn = _interpolatePoseSequence(base, startPose, leadInFrames);
      if (leadIn.isNotEmpty) {
        frames.addAll(leadIn.take(leadIn.length - 1));
      }
    }

    frames.addAll(
      _interpolatePoseSequence(startPose, bottomPose, profile.downFrames),
    );

    for (var i = 0; i < profile.holdFrames; i++) {
      frames.add(_copyLandmarks(bottomPose));
    }

    final upSequence = _interpolatePoseSequence(
      bottomPose,
      startPose,
      profile.upFrames,
    );
    if (upSequence.isNotEmpty) {
      frames.addAll(upSequence.skip(1));
    }

    return CorrectFormSkeletonVideo(
      frames: List.unmodifiable(frames),
      frameInterval: frameInterval,
    );
  }

  Map<PoseLandmarkType, Offset> _startPose(
    ExerciseType exercise,
    Map<PoseLandmarkType, Offset> base,
    _ExerciseMotionProfile profile,
  ) {
    switch (exercise) {
      case ExerciseType.squat:
        return _buildSquatPose(base, 0.0, profile);
      case ExerciseType.pushup:
        return _buildPushupPose(base, 0.0, profile);
      case ExerciseType.deadlift:
        return _buildDeadliftPose(base, 0.0, profile);
    }
  }

  Map<PoseLandmarkType, Offset> _bottomPose(
    ExerciseType exercise,
    Map<PoseLandmarkType, Offset> base,
    _ExerciseMotionProfile profile,
  ) {
    switch (exercise) {
      case ExerciseType.squat:
        return _buildSquatPose(base, 1.0, profile);
      case ExerciseType.pushup:
        return _buildPushupPose(base, 1.0, profile);
      case ExerciseType.deadlift:
        return _buildDeadliftPose(base, 1.0, profile);
    }
  }

  Map<PoseLandmarkType, Offset> _buildCanonicalSquatPose(
    Map<PoseLandmarkType, Offset> base,
    double progress,
    _ExerciseMotionProfile profile,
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
    final legLength = ((_distance(leftHip, leftAnkle) + _distance(rightHip, rightAnkle)) / 2.0)
        .clamp(1.0, 4000.0);
    final torsoLength = _distance(hipMid, shoulderMid).clamp(1.0, 4000.0);
    final sideBias = shoulderMid.dx >= hipMid.dx ? 1.0 : -1.0;

    final hipDrop = _lerpDouble(legLength * 0.88, legLength * 0.58, progress);
    final hipForward = legLength * _lerpDouble(0.0, 0.03, progress) * sideBias;
    final targetHipMid = Offset(ankleMid.dx + hipForward, ankleMid.dy - hipDrop);

    final spineAngleDeg = _lerpDouble(profile.squatTopSpineAngle, profile.squatBottomSpineAngle, progress);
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
    pose[PoseLandmarkType.leftShoulder] = targetShoulderMid + shoulderOffsetLeft;
    pose[PoseLandmarkType.rightShoulder] = targetShoulderMid + shoulderOffsetRight;

    _solveSquatLeg(
      pose,
      side: _LegSide.left,
      kneeTrackWeight: _lerpDouble(profile.squatKneeTrackStart, profile.squatKneeTrackEnd, progress),
      kneeDepthWeight: _lerpDouble(profile.squatKneeDepthStart, profile.squatKneeDepthEnd, progress),
    );
    _solveSquatLeg(
      pose,
      side: _LegSide.right,
      kneeTrackWeight: _lerpDouble(profile.squatKneeTrackStart, profile.squatKneeTrackEnd, progress),
      kneeDepthWeight: _lerpDouble(profile.squatKneeDepthStart, profile.squatKneeDepthEnd, progress),
    );

    _alignArmsWithTorso(
      pose,
      base,
      armRaiseWeight: _lerpDouble(0.0, 0.06, progress),
    );

    return pose;
  }

  _ExerciseMotionProfile _profileFor(ExerciseType exercise) {
    switch (exercise) {
      case ExerciseType.squat:
        return _squatProfile;
      case ExerciseType.pushup:
        return _pushupProfile;
      case ExerciseType.deadlift:
        return _deadliftProfile;
    }
  }

  Map<PoseLandmarkType, Offset> _buildSquatPose(
    Map<PoseLandmarkType, Offset> base,
    double progress,
    _ExerciseMotionProfile profile,
  ) {
    final pose = _copyLandmarks(base);

    final leftHip = pose[PoseLandmarkType.leftHip];
    final rightHip = pose[PoseLandmarkType.rightHip];
    final leftShoulder = pose[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose[PoseLandmarkType.rightShoulder];
    final leftAnkle = pose[PoseLandmarkType.leftAnkle];
    final rightAnkle = pose[PoseLandmarkType.rightAnkle];
    if (leftHip == null ||
        rightHip == null ||
        leftShoulder == null ||
        rightShoulder == null ||
        leftAnkle == null ||
        rightAnkle == null) {
      return pose;
    }

    final hipMid = _mid(leftHip, rightHip);
    final shoulderMid = _mid(leftShoulder, rightShoulder);
    final legLength =
        ((_distance(leftHip, leftAnkle) + _distance(rightHip, rightAnkle)) /
                2.0)
            .clamp(1.0, 4000.0);
    final torsoLength = _distance(hipMid, shoulderMid).clamp(1.0, 4000.0);

    final topHipMid = hipMid + Offset(0, legLength * profile.squatTopHipShift);
    final bottomHipMid =
        hipMid + Offset(0, legLength * profile.squatBottomHipShift);
    final targetHipMid = Offset.lerp(topHipMid, bottomHipMid, progress)!;

    final hipDelta = targetHipMid - hipMid;
    pose[PoseLandmarkType.leftHip] = leftHip + hipDelta;
    pose[PoseLandmarkType.rightHip] = rightHip + hipDelta;

    final torsoDirection = shoulderMid.dx >= hipMid.dx ? 1.0 : -1.0;
    final spineAngleDeg = _lerpDouble(
        profile.squatTopSpineAngle, profile.squatBottomSpineAngle, progress);
    final spineAngle = spineAngleDeg * math.pi / 180.0;
    final targetShoulderMid = targetHipMid +
        Offset(
          math.sin(spineAngle) * torsoLength * torsoDirection,
          -math.cos(spineAngle) * torsoLength,
        );

    final shoulderOffsetLeft = leftShoulder - shoulderMid;
    final shoulderOffsetRight = rightShoulder - shoulderMid;
    pose[PoseLandmarkType.leftShoulder] =
        targetShoulderMid + shoulderOffsetLeft;
    pose[PoseLandmarkType.rightShoulder] =
        targetShoulderMid + shoulderOffsetRight;

    _solveSquatLeg(
      pose,
      side: _LegSide.left,
      kneeTrackWeight: _lerpDouble(
          profile.squatKneeTrackStart, profile.squatKneeTrackEnd, progress),
      kneeDepthWeight: _lerpDouble(
          profile.squatKneeDepthStart, profile.squatKneeDepthEnd, progress),
    );
    _solveSquatLeg(
      pose,
      side: _LegSide.right,
      kneeTrackWeight: _lerpDouble(
          profile.squatKneeTrackStart, profile.squatKneeTrackEnd, progress),
      kneeDepthWeight: _lerpDouble(
          profile.squatKneeDepthStart, profile.squatKneeDepthEnd, progress),
    );

    _alignArmsWithTorso(pose, base,
        armRaiseWeight: _lerpDouble(0.0, 0.08, progress));
    return pose;
  }

  Map<PoseLandmarkType, Offset> _buildPushupPose(
    Map<PoseLandmarkType, Offset> base,
    double progress,
    _ExerciseMotionProfile profile,
  ) {
    final pose = _copyLandmarks(base);

    final leftShoulder = pose[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose[PoseLandmarkType.rightShoulder];
    final leftHip = pose[PoseLandmarkType.leftHip];
    final rightHip = pose[PoseLandmarkType.rightHip];
    final leftAnkle = pose[PoseLandmarkType.leftAnkle];
    final rightAnkle = pose[PoseLandmarkType.rightAnkle];
    if (leftShoulder == null ||
        rightShoulder == null ||
        leftHip == null ||
        rightHip == null ||
        leftAnkle == null ||
        rightAnkle == null) {
      return pose;
    }

    final shoulderMid = _mid(leftShoulder, rightShoulder);
    final hipMid = _mid(leftHip, rightHip);
    final ankleMid = _mid(leftAnkle, rightAnkle);
    final torsoLen = _distance(shoulderMid, hipMid).clamp(1.0, 4000.0);

    final lowerDirection = _unit(ankleMid - shoulderMid);
    final normal = Offset(-lowerDirection.dy, lowerDirection.dx);
    final chestLowering =
        torsoLen * _lerpDouble(0.0, profile.pushupChestDrop, progress);
    final shoulderShift = normal * chestLowering;

    final targetShoulderMid = shoulderMid + shoulderShift;
    final shoulderDelta = targetShoulderMid - shoulderMid;
    pose[PoseLandmarkType.leftShoulder] = leftShoulder + shoulderDelta;
    pose[PoseLandmarkType.rightShoulder] = rightShoulder + shoulderDelta;

    final lineA = targetShoulderMid;
    final lineB = ankleMid;
    final leftHipTarget =
        _projectToLineRatio(leftHip, shoulderMid, ankleMid, lineA, lineB);
    final rightHipTarget =
        _projectToLineRatio(rightHip, shoulderMid, ankleMid, lineA, lineB);
    final leftKnee = pose[PoseLandmarkType.leftKnee];
    final rightKnee = pose[PoseLandmarkType.rightKnee];
    if (leftHipTarget != null) {
      pose[PoseLandmarkType.leftHip] = leftHipTarget;
    }
    if (rightHipTarget != null) {
      pose[PoseLandmarkType.rightHip] = rightHipTarget;
    }
    if (leftKnee != null) {
      pose[PoseLandmarkType.leftKnee] = _projectToLineRatio(
            leftKnee,
            shoulderMid,
            ankleMid,
            lineA,
            lineB,
          ) ??
          leftKnee;
    }
    if (rightKnee != null) {
      pose[PoseLandmarkType.rightKnee] = _projectToLineRatio(
            rightKnee,
            shoulderMid,
            ankleMid,
            lineA,
            lineB,
          ) ??
          rightKnee;
    }

    _solvePushupArm(pose, base, _ArmSide.left, progress, profile);
    _solvePushupArm(pose, base, _ArmSide.right, progress, profile);
    return pose;
  }

  Map<PoseLandmarkType, Offset> _buildDeadliftPose(
    Map<PoseLandmarkType, Offset> base,
    double progress,
    _ExerciseMotionProfile profile,
  ) {
    final pose = _copyLandmarks(base);
    final leftHip = pose[PoseLandmarkType.leftHip];
    final rightHip = pose[PoseLandmarkType.rightHip];
    final leftShoulder = pose[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose[PoseLandmarkType.rightShoulder];
    final leftAnkle = pose[PoseLandmarkType.leftAnkle];
    final rightAnkle = pose[PoseLandmarkType.rightAnkle];
    if (leftHip == null ||
        rightHip == null ||
        leftShoulder == null ||
        rightShoulder == null ||
        leftAnkle == null ||
        rightAnkle == null) {
      return pose;
    }

    final hipMid = _mid(leftHip, rightHip);
    final shoulderMid = _mid(leftShoulder, rightShoulder);
    final legLength =
        ((_distance(leftHip, leftAnkle) + _distance(rightHip, rightAnkle)) /
                2.0)
            .clamp(1.0, 4000.0);
    final torsoLength = _distance(hipMid, shoulderMid).clamp(1.0, 4000.0);

    final orientation = shoulderMid.dx >= hipMid.dx ? 1.0 : -1.0;
    final hipBackShift =
        legLength * _lerpDouble(0.0, profile.deadliftHipBack, progress);
    final hipDownShift = legLength *
        _lerpDouble(profile.deadliftHipTopShift, profile.deadliftHipBottomShift,
            progress);
    final targetHipMid =
        hipMid + Offset(-orientation * hipBackShift, hipDownShift);
    final hipDelta = targetHipMid - hipMid;

    pose[PoseLandmarkType.leftHip] = leftHip + hipDelta;
    pose[PoseLandmarkType.rightHip] = rightHip + hipDelta;

    final spineAngleDeg = _lerpDouble(profile.deadliftTopSpineAngle,
        profile.deadliftBottomSpineAngle, progress);
    final spineAngle = spineAngleDeg * math.pi / 180.0;
    final targetShoulderMid = targetHipMid +
        Offset(
          math.sin(spineAngle) * torsoLength * orientation,
          -math.cos(spineAngle) * torsoLength,
        );

    final leftShoulderOffset = leftShoulder - shoulderMid;
    final rightShoulderOffset = rightShoulder - shoulderMid;
    pose[PoseLandmarkType.leftShoulder] =
        targetShoulderMid + leftShoulderOffset;
    pose[PoseLandmarkType.rightShoulder] =
        targetShoulderMid + rightShoulderOffset;

    _solveDeadliftLeg(
      pose,
      side: _LegSide.left,
      kneeForwardWeight: _lerpDouble(profile.deadliftKneeForwardStart,
          profile.deadliftKneeForwardEnd, progress),
      kneeDepthWeight: _lerpDouble(profile.deadliftKneeDepthStart,
          profile.deadliftKneeDepthEnd, progress),
    );
    _solveDeadliftLeg(
      pose,
      side: _LegSide.right,
      kneeForwardWeight: _lerpDouble(profile.deadliftKneeForwardStart,
          profile.deadliftKneeForwardEnd, progress),
      kneeDepthWeight: _lerpDouble(profile.deadliftKneeDepthStart,
          profile.deadliftKneeDepthEnd, progress),
    );

    _alignDeadliftArms(pose, base, orientation);
    return pose;
  }

  List<Map<PoseLandmarkType, Offset>> _interpolatePoseSequence(
    Map<PoseLandmarkType, Offset> from,
    Map<PoseLandmarkType, Offset> to,
    int frameCount,
  ) {
    if (frameCount <= 1) {
      return [_copyLandmarks(from)];
    }

    final frames = <Map<PoseLandmarkType, Offset>>[];
    for (var i = 0; i < frameCount; i++) {
      final t = i / (frameCount - 1);
      final eased = _easeInOutCubic(t);
      frames.add(_interpolateLandmarks(from, to, eased));
    }
    return frames;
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
          knee.dy, _lerpDouble(hip.dy, ankle.dy, kneeDepthWeight), 0.85),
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

  void _solveDeadliftLeg(
    Map<PoseLandmarkType, Offset> pose, {
    required _LegSide side,
    required double kneeForwardWeight,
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
      _lerpDouble(
          knee.dx, _lerpDouble(hip.dx, ankle.dx, 0.6), kneeForwardWeight),
      _lerpDouble(knee.dy, _lerpDouble(hip.dy, ankle.dy, kneeDepthWeight), 0.8),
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

  void _solvePushupArm(
    Map<PoseLandmarkType, Offset> pose,
    Map<PoseLandmarkType, Offset> base,
    _ArmSide side,
    double progress,
    _ExerciseMotionProfile profile,
  ) {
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
    final currentElbow = pose[elbowType];
    if (shoulder == null ||
        baseElbow == null ||
        baseWrist == null ||
        currentElbow == null) {
      return;
    }

    final wrist = Offset.lerp(
      baseWrist,
      Offset(
        baseWrist.dx,
        baseWrist.dy + _distance(shoulder, baseWrist) * profile.pushupWristDrop,
      ),
      progress,
    )!;
    pose[wristType] = wrist;

    final upperLen = _distance(base[shoulderType] ?? shoulder, baseElbow);
    final lowerLen = _distance(baseElbow, baseWrist);
    final bendHint = Offset(
      _lerpDouble(
        currentElbow.dx,
        (shoulder.dx + wrist.dx) / 2.0,
        _lerpDouble(
            profile.pushupElbowBendStart, profile.pushupElbowBendEnd, progress),
      ),
      _lerpDouble(currentElbow.dy,
          math.max(shoulder.dy, wrist.dy) + upperLen * 0.32, progress),
    );

    final solvedElbow = _solveIntermediateJoint(
      root: shoulder,
      end: wrist,
      rootToJointLength: upperLen,
      jointToEndLength: lowerLen,
      hint: bendHint,
    );
    if (solvedElbow != null) {
      pose[elbowType] = solvedElbow;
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

  void _alignDeadliftArms(
    Map<PoseLandmarkType, Offset> pose,
    Map<PoseLandmarkType, Offset> base,
    double orientation,
  ) {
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
      final baseShoulder = base[shoulderType];
      final baseElbow = base[elbowType];
      final baseWrist = base[wristType];
      if (shoulder == null ||
          baseShoulder == null ||
          baseElbow == null ||
          baseWrist == null) {
        continue;
      }

      final upper = _distance(baseShoulder, baseElbow);
      final lower = _distance(baseElbow, baseWrist);
      final handDrop = (upper + lower) * 0.92;
      final wrist = shoulder + Offset(orientation * upper * 0.06, handDrop);
      final elbowHint =
          shoulder + Offset(orientation * upper * 0.05, upper * 0.52);
      final elbow = _solveIntermediateJoint(
        root: shoulder,
        end: wrist,
        rootToJointLength: upper,
        jointToEndLength: lower,
        hint: elbowHint,
      );
      if (elbow != null) {
        pose[elbowType] = elbow;
      }
      pose[wristType] = wrist;
    }
  }

  Map<PoseLandmarkType, Offset> _interpolateLandmarks(
    Map<PoseLandmarkType, Offset> from,
    Map<PoseLandmarkType, Offset> to,
    double t,
  ) {
    final result = <PoseLandmarkType, Offset>{};
    final keys = <PoseLandmarkType>{...from.keys, ...to.keys};
    for (final key in keys) {
      final a = from[key];
      final b = to[key];
      if (a != null && b != null) {
        result[key] = Offset.lerp(a, b, t)!;
      } else if (a != null) {
        result[key] = a;
      } else if (b != null) {
        result[key] = b;
      }
    }
    return result;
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

  Offset? _projectToLineRatio(
    Offset point,
    Offset baseShoulderMid,
    Offset baseAnkleMid,
    Offset targetShoulderMid,
    Offset targetAnkleMid,
  ) {
    final baseAxis = baseAnkleMid - baseShoulderMid;
    final baseLenSq = baseAxis.dx * baseAxis.dx + baseAxis.dy * baseAxis.dy;
    if (baseLenSq < 1e-4) {
      return null;
    }

    final ratio = ((point.dx - baseShoulderMid.dx) * baseAxis.dx +
            (point.dy - baseShoulderMid.dy) * baseAxis.dy) /
        baseLenSq;
    final targetAxis = targetAnkleMid - targetShoulderMid;
    return targetShoulderMid + targetAxis * ratio;
  }

  double _easeInOutCubic(double t) {
    if (t < 0.5) {
      return 4.0 * t * t * t;
    }
    return 1.0 - math.pow(-2.0 * t + 2.0, 3).toDouble() / 2.0;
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

  Offset _unit(Offset value) {
    final length = value.distance;
    if (length < 1e-4) {
      return const Offset(1, 0);
    }
    return value / length;
  }
}

enum _LegSide { left, right }

enum _ArmSide { left, right }

class _ExerciseMotionProfile {
  const _ExerciseMotionProfile({
    required this.downFrames,
    required this.holdFrames,
    required this.upFrames,
    this.squatTopHipShift = -0.09,
    this.squatBottomHipShift = 0.09,
    this.squatTopSpineAngle = 8,
    this.squatBottomSpineAngle = 20,
    this.squatKneeTrackStart = 0.28,
    this.squatKneeTrackEnd = 0.72,
    this.squatKneeDepthStart = 0.48,
    this.squatKneeDepthEnd = 0.58,
    this.pushupChestDrop = 0.18,
    this.pushupWristDrop = 0.03,
    this.pushupElbowBendStart = 0.22,
    this.pushupElbowBendEnd = 0.82,
    this.deadliftHipBack = 0.24,
    this.deadliftHipTopShift = -0.05,
    this.deadliftHipBottomShift = 0.09,
    this.deadliftTopSpineAngle = 12,
    this.deadliftBottomSpineAngle = 34,
    this.deadliftKneeForwardStart = 0.2,
    this.deadliftKneeForwardEnd = 0.34,
    this.deadliftKneeDepthStart = 0.46,
    this.deadliftKneeDepthEnd = 0.5,
  });

  final int downFrames;
  final int holdFrames;
  final int upFrames;

  final double squatTopHipShift;
  final double squatBottomHipShift;
  final double squatTopSpineAngle;
  final double squatBottomSpineAngle;
  final double squatKneeTrackStart;
  final double squatKneeTrackEnd;
  final double squatKneeDepthStart;
  final double squatKneeDepthEnd;

  final double pushupChestDrop;
  final double pushupWristDrop;
  final double pushupElbowBendStart;
  final double pushupElbowBendEnd;

  final double deadliftHipBack;
  final double deadliftHipTopShift;
  final double deadliftHipBottomShift;
  final double deadliftTopSpineAngle;
  final double deadliftBottomSpineAngle;
  final double deadliftKneeForwardStart;
  final double deadliftKneeForwardEnd;
  final double deadliftKneeDepthStart;
  final double deadliftKneeDepthEnd;
}
