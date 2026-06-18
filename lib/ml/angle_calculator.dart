import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

class JointPoint {
  const JointPoint(this.x, this.y);

  final double x;
  final double y;
}

class SquatFeatures {
  const SquatFeatures({
    required this.leftKneeAngle,
    required this.rightKneeAngle,
    required this.leftHipAngle,
    required this.rightHipAngle,
    required this.spineAngle,
    required this.avgKneeAngle,
    required this.kneeSymmetry,
  });

  final double leftKneeAngle;
  final double rightKneeAngle;
  final double leftHipAngle;
  final double rightHipAngle;
  final double spineAngle;
  final double avgKneeAngle;
  final double kneeSymmetry;

  double valueFor(String featureName) {
    switch (featureName) {
      case 'left_knee_angle':
        return leftKneeAngle;
      case 'right_knee_angle':
        return rightKneeAngle;
      case 'left_hip_angle':
        return leftHipAngle;
      case 'right_hip_angle':
        return rightHipAngle;
      case 'spine_angle':
        return spineAngle;
      case 'avg_knee_angle':
        return avgKneeAngle;
      case 'knee_symmetry':
        return kneeSymmetry;
      default:
        throw ArgumentError('Unknown model feature: $featureName');
    }
  }

  List<double> toModelInput(List<String> featureCols) {
    return featureCols.map(valueFor).toList(growable: false);
  }
}

class AngleCalculator {
  const AngleCalculator();

  // Dart translation of ml/train_squat_phase_model.py compute_angle().
  double computeAngle(
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
  ) {
    final v1x = ax - bx;
    final v1y = ay - by;
    final v2x = cx - bx;
    final v2y = cy - by;
    final mag =
        math.sqrt(v1x * v1x + v1y * v1y) * math.sqrt(v2x * v2x + v2y * v2y);

    if (mag < 1e-8) {
      return 0.0;
    }

    final cosine = ((v1x * v2x + v1y * v2y) / mag).clamp(-1.0, 1.0);
    return math.acos(cosine) * 180.0 / math.pi;
  }

  SquatFeatures? fromPose(Pose pose) {
    final landmarks = pose.landmarks;

    final leftShoulder = _point(landmarks, PoseLandmarkType.leftShoulder);
    final rightShoulder = _point(landmarks, PoseLandmarkType.rightShoulder);
    final leftHip = _point(landmarks, PoseLandmarkType.leftHip);
    final rightHip = _point(landmarks, PoseLandmarkType.rightHip);
    final leftKnee = _point(landmarks, PoseLandmarkType.leftKnee);
    final rightKnee = _point(landmarks, PoseLandmarkType.rightKnee);
    final leftAnkle = _point(landmarks, PoseLandmarkType.leftAnkle);
    final rightAnkle = _point(landmarks, PoseLandmarkType.rightAnkle);

    if (leftShoulder == null ||
        rightShoulder == null ||
        leftHip == null ||
        rightHip == null ||
        leftKnee == null ||
        rightKnee == null ||
        leftAnkle == null ||
        rightAnkle == null) {
      return null;
    }

    final leftKneeAngle = computeAngle(
      leftHip.x,
      leftHip.y,
      leftKnee.x,
      leftKnee.y,
      leftAnkle.x,
      leftAnkle.y,
    );
    final rightKneeAngle = computeAngle(
      rightHip.x,
      rightHip.y,
      rightKnee.x,
      rightKnee.y,
      rightAnkle.x,
      rightAnkle.y,
    );
    final leftHipAngle = computeAngle(
      leftShoulder.x,
      leftShoulder.y,
      leftHip.x,
      leftHip.y,
      leftKnee.x,
      leftKnee.y,
    );
    final rightHipAngle = computeAngle(
      rightShoulder.x,
      rightShoulder.y,
      rightHip.x,
      rightHip.y,
      rightKnee.x,
      rightKnee.y,
    );

    final midShoulder = JointPoint(
      (leftShoulder.x + rightShoulder.x) / 2.0,
      (leftShoulder.y + rightShoulder.y) / 2.0,
    );
    final midHip = JointPoint(
      (leftHip.x + rightHip.x) / 2.0,
      (leftHip.y + rightHip.y) / 2.0,
    );
    final spineX = midShoulder.x - midHip.x;
    final spineY = midShoulder.y - midHip.y;
    final mag = math.sqrt(spineX * spineX + spineY * spineY);
    final spineAngle = mag > 1e-8
        ? math.acos(((-spineY) / mag).clamp(-1.0, 1.0)) * 180.0 / math.pi
        : 0.0;

    final avgKneeAngle = (leftKneeAngle + rightKneeAngle) / 2.0;
    final kneeSymmetry = (leftKneeAngle - rightKneeAngle).abs();

    return SquatFeatures(
      leftKneeAngle: leftKneeAngle,
      rightKneeAngle: rightKneeAngle,
      leftHipAngle: leftHipAngle,
      rightHipAngle: rightHipAngle,
      spineAngle: spineAngle,
      avgKneeAngle: avgKneeAngle,
      kneeSymmetry: kneeSymmetry,
    );
  }

  JointPoint? _point(
    Map<PoseLandmarkType, PoseLandmark> landmarks,
    PoseLandmarkType type,
  ) {
    final landmark = landmarks[type];
    if (landmark == null || landmark.likelihood < 0.35) {
      return null;
    }
    return JointPoint(landmark.x, landmark.y);
  }
}
