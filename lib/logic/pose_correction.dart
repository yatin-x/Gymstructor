import 'dart:math' as math;
import 'dart:ui';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../ml/angle_calculator.dart';
import 'exercise_type.dart';

class PoseCorrectionIssue {
  const PoseCorrectionIssue({
    required this.message,
    required this.joints,
  });

  final String message;
  final List<PoseLandmarkType> joints;
}

class PoseCorrection {
  const PoseCorrection({
    required this.correctedLandmarks,
    required this.issues,
  });

  const PoseCorrection.none()
      : correctedLandmarks = const {},
        issues = const [];

  final Map<PoseLandmarkType, Offset> correctedLandmarks;
  final List<PoseCorrectionIssue> issues;

  bool get hasCorrection => correctedLandmarks.isNotEmpty && issues.isNotEmpty;

  PoseCorrection withLandmarks(Map<PoseLandmarkType, Offset> landmarks) {
    return PoseCorrection(correctedLandmarks: landmarks, issues: issues);
  }
}

class PoseCorrector {
  const PoseCorrector();

  static const _upperBody = [
    PoseLandmarkType.leftShoulder,
    PoseLandmarkType.rightShoulder,
    PoseLandmarkType.leftElbow,
    PoseLandmarkType.rightElbow,
    PoseLandmarkType.leftWrist,
    PoseLandmarkType.rightWrist,
  ];

  static const _torso = [
    PoseLandmarkType.leftShoulder,
    PoseLandmarkType.rightShoulder,
    PoseLandmarkType.leftElbow,
    PoseLandmarkType.rightElbow,
    PoseLandmarkType.leftWrist,
    PoseLandmarkType.rightWrist,
    PoseLandmarkType.leftHip,
    PoseLandmarkType.rightHip,
  ];

  PoseCorrection evaluate({
    required ExerciseType? exercise,
    required Pose? pose,
    required PoseFeatures? features,
    required String phase,
  }) {
    if (exercise == null || pose == null || features == null) {
      return const PoseCorrection.none();
    }

    final corrected = _landmarkOffsets(pose);
    if (corrected.isEmpty) {
      return const PoseCorrection.none();
    }

    final issues = <PoseCorrectionIssue>[];
    switch (exercise) {
      case ExerciseType.squat:
        _correctSquat(corrected, features, phase, issues);
      case ExerciseType.pushup:
        _correctPushup(corrected, features, phase, issues);
      case ExerciseType.deadlift:
        _correctDeadlift(corrected, features, phase, issues);
    }

    if (issues.isEmpty) {
      return const PoseCorrection.none();
    }

    return PoseCorrection(
      correctedLandmarks: Map.unmodifiable(corrected),
      issues: List.unmodifiable(issues),
    );
  }

  void _correctSquat(
    Map<PoseLandmarkType, Offset> points,
    PoseFeatures features,
    String phase,
    List<PoseCorrectionIssue> issues,
  ) {
    if (features.spineAngle > 35.0) {
      _setSpineAngle(points, 18.0);
      issues.add(
        const PoseCorrectionIssue(
          message: 'Keep chest tall',
          joints: [
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.leftHip,
            PoseLandmarkType.rightHip,
          ],
        ),
      );
    }

    if (_kneesCollapsed(points)) {
      _moveKneesTowardAnkles(points);
      issues.add(
        const PoseCorrectionIssue(
          message: 'Move knees outward over feet',
          joints: [
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.rightKnee,
          ],
        ),
      );
    }

    if (features.kneeSymmetry > 18.0) {
      _levelPair(
        points,
        PoseLandmarkType.leftKnee,
        PoseLandmarkType.rightKnee,
      );
      issues.add(
        const PoseCorrectionIssue(
          message: 'Balance both knees',
          joints: [
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.rightKnee,
          ],
        ),
      );
    }

    if (phase == 'down' && features.avgKneeAngle > 105.0) {
      final legLength = _segmentLength(
            points,
            PoseLandmarkType.leftHip,
            PoseLandmarkType.leftAnkle,
          ) ??
          _segmentLength(
            points,
            PoseLandmarkType.rightHip,
            PoseLandmarkType.rightAnkle,
          ) ??
          80.0;
      _shift(points, _torso, Offset(0, legLength * 0.08));
      issues.add(
        const PoseCorrectionIssue(
          message: 'Drop hips lower',
          joints: [
            PoseLandmarkType.leftHip,
            PoseLandmarkType.rightHip,
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.rightKnee,
          ],
        ),
      );
    }
  }

  void _correctPushup(
    Map<PoseLandmarkType, Offset> points,
    PoseFeatures features,
    String phase,
    List<PoseCorrectionIssue> issues,
  ) {
    if (features.elbowSymmetry > 22.0) {
      _levelPair(
        points,
        PoseLandmarkType.leftElbow,
        PoseLandmarkType.rightElbow,
      );
      issues.add(
        const PoseCorrectionIssue(
          message: 'Even out both arms',
          joints: [
            PoseLandmarkType.leftElbow,
            PoseLandmarkType.rightElbow,
          ],
        ),
      );
    }

    if (features.leftHipAngle < 150.0 || features.rightHipAngle < 150.0) {
      _straightenPlank(points);
      issues.add(
        const PoseCorrectionIssue(
          message: 'Keep hips in line',
          joints: [
            PoseLandmarkType.leftHip,
            PoseLandmarkType.rightHip,
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.rightKnee,
          ],
        ),
      );
    }

    if (phase == 'down' && features.avgElbowAngle > 110.0) {
      final armLength = _segmentLength(
            points,
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.leftWrist,
          ) ??
          _segmentLength(
            points,
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.rightWrist,
          ) ??
          70.0;
      _shift(points, _torso, Offset(0, armLength * 0.08));
      issues.add(
        const PoseCorrectionIssue(
          message: 'Lower chest',
          joints: [
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.leftElbow,
            PoseLandmarkType.rightElbow,
          ],
        ),
      );
    }
  }

  void _correctDeadlift(
    Map<PoseLandmarkType, Offset> points,
    PoseFeatures features,
    String phase,
    List<PoseCorrectionIssue> issues,
  ) {
    if (features.hipSymmetry > 20.0) {
      _levelPair(
        points,
        PoseLandmarkType.leftHip,
        PoseLandmarkType.rightHip,
      );
      issues.add(
        const PoseCorrectionIssue(
          message: 'Hinge evenly',
          joints: [
            PoseLandmarkType.leftHip,
            PoseLandmarkType.rightHip,
          ],
        ),
      );
    }

    if (phase == 'down' && features.avgKneeAngle < 115.0) {
      _softenKneeBend(points);
      issues.add(
        const PoseCorrectionIssue(
          message: 'Push hips back, bend knees less',
          joints: [
            PoseLandmarkType.leftHip,
            PoseLandmarkType.rightHip,
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.rightKnee,
          ],
        ),
      );
    }

    if (phase == 'down' && features.avgHipAngle > 100.0) {
      _setSpineAngle(points, 45.0);
      issues.add(
        const PoseCorrectionIssue(
          message: 'Hinge deeper',
          joints: [
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.leftHip,
            PoseLandmarkType.rightHip,
          ],
        ),
      );
    }

    if (features.spineAngle > 70.0) {
      _setSpineAngle(points, 38.0);
      issues.add(
        const PoseCorrectionIssue(
          message: 'Keep back straight',
          joints: [
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.leftHip,
            PoseLandmarkType.rightHip,
          ],
        ),
      );
    }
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

  void _setSpineAngle(
    Map<PoseLandmarkType, Offset> points,
    double targetAngle,
  ) {
    final hipMid = _midpoint(
      points,
      PoseLandmarkType.leftHip,
      PoseLandmarkType.rightHip,
    );
    final shoulderMid = _midpoint(
      points,
      PoseLandmarkType.leftShoulder,
      PoseLandmarkType.rightShoulder,
    );
    if (hipMid == null || shoulderMid == null) {
      return;
    }

    final length = (shoulderMid - hipMid).distance;
    if (length < 1.0) {
      return;
    }

    final direction = shoulderMid.dx >= hipMid.dx ? 1.0 : -1.0;
    final radians = targetAngle * math.pi / 180.0;
    final targetShoulderMid = hipMid +
        Offset(
          math.sin(radians) * length * direction,
          -math.cos(radians) * length,
        );
    _shift(points, _upperBody, targetShoulderMid - shoulderMid);
  }

  bool _kneesCollapsed(Map<PoseLandmarkType, Offset> points) {
    final leftKnee = points[PoseLandmarkType.leftKnee];
    final rightKnee = points[PoseLandmarkType.rightKnee];
    final leftAnkle = points[PoseLandmarkType.leftAnkle];
    final rightAnkle = points[PoseLandmarkType.rightAnkle];
    if (leftKnee == null ||
        rightKnee == null ||
        leftAnkle == null ||
        rightAnkle == null) {
      return false;
    }

    final kneeWidth = (leftKnee.dx - rightKnee.dx).abs();
    final ankleWidth = (leftAnkle.dx - rightAnkle.dx).abs();
    return ankleWidth > 1.0 && kneeWidth < ankleWidth * 0.75;
  }

  void _moveKneesTowardAnkles(Map<PoseLandmarkType, Offset> points) {
    final leftKnee = points[PoseLandmarkType.leftKnee];
    final rightKnee = points[PoseLandmarkType.rightKnee];
    final leftAnkle = points[PoseLandmarkType.leftAnkle];
    final rightAnkle = points[PoseLandmarkType.rightAnkle];
    if (leftKnee != null && leftAnkle != null) {
      points[PoseLandmarkType.leftKnee] = Offset.lerp(
        leftKnee,
        Offset(leftAnkle.dx, leftKnee.dy),
        0.55,
      )!;
    }
    if (rightKnee != null && rightAnkle != null) {
      points[PoseLandmarkType.rightKnee] = Offset.lerp(
        rightKnee,
        Offset(rightAnkle.dx, rightKnee.dy),
        0.55,
      )!;
    }
  }

  void _straightenPlank(Map<PoseLandmarkType, Offset> points) {
    final shoulderMid = _midpoint(
      points,
      PoseLandmarkType.leftShoulder,
      PoseLandmarkType.rightShoulder,
    );
    final ankleMid = _midpoint(
      points,
      PoseLandmarkType.leftAnkle,
      PoseLandmarkType.rightAnkle,
    );
    final hipMid = _midpoint(
      points,
      PoseLandmarkType.leftHip,
      PoseLandmarkType.rightHip,
    );
    if (shoulderMid == null || ankleMid == null || hipMid == null) {
      return;
    }

    final projectedHip = _projectPointToLine(hipMid, shoulderMid, ankleMid);
    final hipDelta = projectedHip - hipMid;
    _shift(
      points,
      const [PoseLandmarkType.leftHip, PoseLandmarkType.rightHip],
      hipDelta,
    );
    _shift(
      points,
      const [PoseLandmarkType.leftKnee, PoseLandmarkType.rightKnee],
      hipDelta * 0.55,
    );
  }

  void _softenKneeBend(Map<PoseLandmarkType, Offset> points) {
    for (final side in [
      (
        hip: PoseLandmarkType.leftHip,
        knee: PoseLandmarkType.leftKnee,
        ankle: PoseLandmarkType.leftAnkle,
      ),
      (
        hip: PoseLandmarkType.rightHip,
        knee: PoseLandmarkType.rightKnee,
        ankle: PoseLandmarkType.rightAnkle,
      ),
    ]) {
      final hip = points[side.hip];
      final knee = points[side.knee];
      final ankle = points[side.ankle];
      if (hip == null || knee == null || ankle == null) {
        continue;
      }
      final target = Offset.lerp(knee, Offset(ankle.dx, hip.dy), 0.25)!;
      points[side.knee] = target;
    }
  }

  void _levelPair(
    Map<PoseLandmarkType, Offset> points,
    PoseLandmarkType first,
    PoseLandmarkType second,
  ) {
    final firstPoint = points[first];
    final secondPoint = points[second];
    if (firstPoint == null || secondPoint == null) {
      return;
    }

    final averageY = (firstPoint.dy + secondPoint.dy) / 2.0;
    points[first] = Offset(firstPoint.dx, averageY);
    points[second] = Offset(secondPoint.dx, averageY);
  }

  void _shift(
    Map<PoseLandmarkType, Offset> points,
    List<PoseLandmarkType> types,
    Offset delta,
  ) {
    for (final type in types) {
      final point = points[type];
      if (point != null) {
        points[type] = point + delta;
      }
    }
  }

  Offset? _midpoint(
    Map<PoseLandmarkType, Offset> points,
    PoseLandmarkType first,
    PoseLandmarkType second,
  ) {
    final firstPoint = points[first];
    final secondPoint = points[second];
    if (firstPoint == null || secondPoint == null) {
      return null;
    }
    return Offset(
      (firstPoint.dx + secondPoint.dx) / 2.0,
      (firstPoint.dy + secondPoint.dy) / 2.0,
    );
  }

  Offset _projectPointToLine(Offset point, Offset lineA, Offset lineB) {
    final line = lineB - lineA;
    final lengthSquared = line.dx * line.dx + line.dy * line.dy;
    if (lengthSquared < 1.0) {
      return point;
    }
    final t = ((point.dx - lineA.dx) * line.dx +
            (point.dy - lineA.dy) * line.dy) /
        lengthSquared;
    return lineA + line * t.clamp(0.0, 1.0);
  }

  double? _segmentLength(
    Map<PoseLandmarkType, Offset> points,
    PoseLandmarkType first,
    PoseLandmarkType second,
  ) {
    final firstPoint = points[first];
    final secondPoint = points[second];
    if (firstPoint == null || secondPoint == null) {
      return null;
    }
    return (firstPoint - secondPoint).distance;
  }
}
