import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

class JointPoint {
  const JointPoint(this.x, this.y);

  final double x;
  final double y;
}

class PoseFeatures {
  const PoseFeatures({
    required this.leftKneeAngle,
    required this.rightKneeAngle,
    required this.leftHipAngle,
    required this.rightHipAngle,
    required this.leftElbowAngle,
    required this.rightElbowAngle,
    required this.leftShoulderAngle,
    required this.rightShoulderAngle,
    required this.spineAngle,
    required this.avgKneeAngle,
    required this.kneeSymmetry,
    required this.avgHipAngle,
    required this.hipSymmetry,
    required this.avgElbowAngle,
    required this.elbowSymmetry,
    required this.landmarkValues,
  });

  final double leftKneeAngle;
  final double rightKneeAngle;
  final double leftHipAngle;
  final double rightHipAngle;
  final double leftElbowAngle;
  final double rightElbowAngle;
  final double leftShoulderAngle;
  final double rightShoulderAngle;
  final double spineAngle;
  final double avgKneeAngle;
  final double kneeSymmetry;
  final double avgHipAngle;
  final double hipSymmetry;
  final double avgElbowAngle;
  final double elbowSymmetry;
  final Map<String, double> landmarkValues;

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
      case 'left_elbow_angle':
        return leftElbowAngle;
      case 'right_elbow_angle':
        return rightElbowAngle;
      case 'left_shoulder_angle':
        return leftShoulderAngle;
      case 'right_shoulder_angle':
        return rightShoulderAngle;
      case 'spine_angle':
        return spineAngle;
      case 'avg_knee_angle':
        return avgKneeAngle;
      case 'knee_symmetry':
        return kneeSymmetry;
      case 'avg_hip_angle':
        return avgHipAngle;
      case 'hip_symmetry':
        return hipSymmetry;
      case 'avg_elbow_angle':
        return avgElbowAngle;
      case 'elbow_symmetry':
        return elbowSymmetry;
      default:
        final landmarkValue = landmarkValues[featureName];
        if (landmarkValue != null) {
          return landmarkValue;
        }
        throw ArgumentError('Unknown model feature: $featureName');
    }
  }

  List<double> toModelInput(List<String> featureCols) {
    return featureCols.map(valueFor).toList(growable: false);
  }
}

typedef SquatFeatures = PoseFeatures;

class AngleCalculator {
  const AngleCalculator();

  static const landmarkTypes = <String, PoseLandmarkType>{
    'nose': PoseLandmarkType.nose,
    'left_eye_inner': PoseLandmarkType.leftEyeInner,
    'left_eye': PoseLandmarkType.leftEye,
    'left_eye_outer': PoseLandmarkType.leftEyeOuter,
    'right_eye_inner': PoseLandmarkType.rightEyeInner,
    'right_eye': PoseLandmarkType.rightEye,
    'right_eye_outer': PoseLandmarkType.rightEyeOuter,
    'left_ear': PoseLandmarkType.leftEar,
    'right_ear': PoseLandmarkType.rightEar,
    'mouth_left': PoseLandmarkType.leftMouth,
    'mouth_right': PoseLandmarkType.rightMouth,
    'left_shoulder': PoseLandmarkType.leftShoulder,
    'right_shoulder': PoseLandmarkType.rightShoulder,
    'left_elbow': PoseLandmarkType.leftElbow,
    'right_elbow': PoseLandmarkType.rightElbow,
    'left_wrist': PoseLandmarkType.leftWrist,
    'right_wrist': PoseLandmarkType.rightWrist,
    'left_pinky_1': PoseLandmarkType.leftPinky,
    'right_pinky_1': PoseLandmarkType.rightPinky,
    'left_index_1': PoseLandmarkType.leftIndex,
    'right_index_1': PoseLandmarkType.rightIndex,
    'left_thumb_2': PoseLandmarkType.leftThumb,
    'right_thumb_2': PoseLandmarkType.rightThumb,
    'left_hip': PoseLandmarkType.leftHip,
    'right_hip': PoseLandmarkType.rightHip,
    'left_knee': PoseLandmarkType.leftKnee,
    'right_knee': PoseLandmarkType.rightKnee,
    'left_ankle': PoseLandmarkType.leftAnkle,
    'right_ankle': PoseLandmarkType.rightAnkle,
    'left_heel': PoseLandmarkType.leftHeel,
    'right_heel': PoseLandmarkType.rightHeel,
    'left_foot_index': PoseLandmarkType.leftFootIndex,
    'right_foot_index': PoseLandmarkType.rightFootIndex,
  };

  // Matches the training scripts' angle formula.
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

  PoseFeatures? fromPose(Pose pose) {
    final landmarks = pose.landmarks;

    final leftShoulder = _point(landmarks, PoseLandmarkType.leftShoulder);
    final rightShoulder = _point(landmarks, PoseLandmarkType.rightShoulder);
    final leftHip = _point(landmarks, PoseLandmarkType.leftHip);
    final rightHip = _point(landmarks, PoseLandmarkType.rightHip);
    final leftKnee = _point(landmarks, PoseLandmarkType.leftKnee);
    final rightKnee = _point(landmarks, PoseLandmarkType.rightKnee);
    final leftAnkle = _point(landmarks, PoseLandmarkType.leftAnkle);
    final rightAnkle = _point(landmarks, PoseLandmarkType.rightAnkle);
    final leftElbow = _point(landmarks, PoseLandmarkType.leftElbow);
    final rightElbow = _point(landmarks, PoseLandmarkType.rightElbow);
    final leftWrist = _point(landmarks, PoseLandmarkType.leftWrist);
    final rightWrist = _point(landmarks, PoseLandmarkType.rightWrist);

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
    final leftElbowAngle = leftElbow != null && leftWrist != null
        ? computeAngle(
            leftShoulder.x,
            leftShoulder.y,
            leftElbow.x,
            leftElbow.y,
            leftWrist.x,
            leftWrist.y,
          )
        : 170.0;
    final rightElbowAngle = rightElbow != null && rightWrist != null
        ? computeAngle(
            rightShoulder.x,
            rightShoulder.y,
            rightElbow.x,
            rightElbow.y,
            rightWrist.x,
            rightWrist.y,
          )
        : 170.0;
    final leftShoulderAngle = leftElbow != null
        ? computeAngle(
            leftHip.x,
            leftHip.y,
            leftShoulder.x,
            leftShoulder.y,
            leftElbow.x,
            leftElbow.y,
          )
        : 90.0;
    final rightShoulderAngle = rightElbow != null
        ? computeAngle(
            rightHip.x,
            rightHip.y,
            rightShoulder.x,
            rightShoulder.y,
            rightElbow.x,
            rightElbow.y,
          )
        : 90.0;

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
    final angleFromX = math.atan2(spineY, spineX) * 180.0 / math.pi;
    var spineAngle = (angleFromX + 90.0).abs();
    if (spineAngle > 90.0) {
      spineAngle = 180.0 - spineAngle;
    }

    final avgKneeAngle = (leftKneeAngle + rightKneeAngle) / 2.0;
    final kneeSymmetry = (leftKneeAngle - rightKneeAngle).abs();
    final avgHipAngle = (leftHipAngle + rightHipAngle) / 2.0;
    final hipSymmetry = (leftHipAngle - rightHipAngle).abs();
    final avgElbowAngle = (leftElbowAngle + rightElbowAngle) / 2.0;
    final elbowSymmetry = (leftElbowAngle - rightElbowAngle).abs();

    return PoseFeatures(
      leftKneeAngle: leftKneeAngle,
      rightKneeAngle: rightKneeAngle,
      leftHipAngle: leftHipAngle,
      rightHipAngle: rightHipAngle,
      leftElbowAngle: leftElbowAngle,
      rightElbowAngle: rightElbowAngle,
      leftShoulderAngle: leftShoulderAngle,
      rightShoulderAngle: rightShoulderAngle,
      spineAngle: spineAngle,
      avgKneeAngle: avgKneeAngle,
      kneeSymmetry: kneeSymmetry,
      avgHipAngle: avgHipAngle,
      hipSymmetry: hipSymmetry,
      avgElbowAngle: avgElbowAngle,
      elbowSymmetry: elbowSymmetry,
      landmarkValues: _normalizedLandmarkValues(pose),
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

  Map<String, double> _normalizedLandmarkValues(Pose pose) {
    final landmarks = pose.landmarks;
    final leftHip = landmarks[PoseLandmarkType.leftHip];
    final rightHip = landmarks[PoseLandmarkType.rightHip];
    final leftShoulder = landmarks[PoseLandmarkType.leftShoulder];
    final rightShoulder = landmarks[PoseLandmarkType.rightShoulder];
    if (leftHip == null ||
        rightHip == null ||
        leftShoulder == null ||
        rightShoulder == null) {
      return const {};
    }

    final midHipX = (leftHip.x + rightHip.x) / 2.0;
    final midHipY = (leftHip.y + rightHip.y) / 2.0;
    final midHipZ = (leftHip.z + rightHip.z) / 2.0;
    final midShoulderX = (leftShoulder.x + rightShoulder.x) / 2.0;
    final midShoulderY = (leftShoulder.y + rightShoulder.y) / 2.0;
    final torsoLength = math.sqrt(
      math.pow(midShoulderX - midHipX, 2) + math.pow(midShoulderY - midHipY, 2),
    );
    final scale = torsoLength > 1e-8 ? 30.0 / torsoLength : 1.0;
    final values = <String, double>{};

    for (final entry in landmarkTypes.entries) {
      final landmark = landmarks[entry.value];
      if (landmark == null) {
        continue;
      }
      values['x_${entry.key}'] = (landmark.x - midHipX) * scale;
      values['y_${entry.key}'] = (landmark.y - midHipY) * scale;
      values['z_${entry.key}'] = (landmark.z - midHipZ) * scale;
    }

    return values;
  }
}
