import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../logic/form_comparator.dart';

class DeviationSkeletonPainter extends CustomPainter {
  DeviationSkeletonPainter({
    required this.pose,
    required this.imageSize,
    required this.imageRotation,
    required this.deviations,
    required this.isGoodForm,
    required this.mirrorHorizontally,
  });

  final Pose? pose;
  final Size? imageSize;
  final InputImageRotation imageRotation;
  final List<JointDeviation> deviations;
  final bool isGoodForm;
  final bool mirrorHorizontally;

  static const _connections = <(PoseLandmarkType, PoseLandmarkType)>[
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder),
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow),
    (PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist),
    (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow),
    (PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist),
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip),
    (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip),
    (PoseLandmarkType.leftHip, PoseLandmarkType.rightHip),
    (PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee),
    (PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle),
    (PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee),
    (PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle),
  ];

  // Map PoseLandmarkType to joint names used in deviations
  static const _landmarkToJointName = <PoseLandmarkType, String>{
    PoseLandmarkType.leftKnee: 'left_knee',
    PoseLandmarkType.rightKnee: 'right_knee',
    PoseLandmarkType.leftHip: 'left_hip',
    PoseLandmarkType.rightHip: 'right_hip',
    PoseLandmarkType.leftElbow: 'left_elbow',
    PoseLandmarkType.rightElbow: 'right_elbow',
  };

  @override
  void paint(Canvas canvas, Size size) {
    final currentPose = pose;
    final currentImageSize = imageSize;
    if (currentPose == null || currentImageSize == null) {
      return;
    }

    final points = _translatedPosePoints(currentPose, currentImageSize, size);

    final skeletonColor =
        isGoodForm ? const Color(0xFF2EE66B) : const Color(0xFFFF4D4D);

    final linePaint = Paint()
      ..color = skeletonColor
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    for (final connection in _connections) {
      final first = points[connection.$1];
      final second = points[connection.$2];
      if (first == null || second == null) {
        continue;
      }
      canvas.drawLine(first, second, linePaint);
    }

    for (final entry in points.entries) {
      final jointName = _landmarkToJointName[entry.key];
      final deviation = jointName == null ? null : _findDeviation(jointName);
      final radius = !isGoodForm && deviation?.isCorrect == false ? 6.0 : 4.0;

      canvas.drawCircle(
        entry.value,
        radius,
        Paint()..color = skeletonColor,
      );
    }
  }

  JointDeviation? _findDeviation(String jointName) {
    for (final deviation in deviations) {
      if (deviation.joint == jointName) {
        return deviation;
      }
    }
    return null;
  }

  Map<PoseLandmarkType, Offset> _translatedPosePoints(
    Pose pose,
    Size source,
    Size target,
  ) {
    final points = <PoseLandmarkType, Offset>{};
    for (final entry in pose.landmarks.entries) {
      if (entry.value.likelihood < 0.25) {
        continue;
      }
      points[entry.key] = _translatePoint(
        Offset(entry.value.x, entry.value.y),
        source,
        target,
      );
    }
    return points;
  }

  Offset _translatePoint(
    Offset point,
    Size source,
    Size target,
  ) {
    final displaySource = switch (imageRotation) {
      InputImageRotation.rotation90deg ||
      InputImageRotation.rotation270deg =>
        Size(source.height, source.width),
      InputImageRotation.rotation0deg ||
      InputImageRotation.rotation180deg =>
        source,
    };
    final fittedRect = _fittedPreviewRect(displaySource, target);
    final translated = Offset(
      fittedRect.left + _translateX(point.dx, source, fittedRect.size),
      fittedRect.top + _translateY(point.dy, source, fittedRect.size),
    );
    if (!mirrorHorizontally) {
      return translated;
    }
    return Offset(
      fittedRect.right - (translated.dx - fittedRect.left),
      translated.dy,
    );
  }

  Rect _fittedPreviewRect(Size source, Size target) {
    final sourceRatio = source.width / source.height;
    final targetRatio = target.width / target.height;
    late final double width;
    late final double height;

    if (targetRatio > sourceRatio) {
      width = target.width;
      height = width / sourceRatio;
    } else {
      height = target.height;
      width = height * sourceRatio;
    }

    return Rect.fromLTWH(
      (target.width - width) / 2.0,
      (target.height - height) / 2.0,
      width,
      height,
    );
  }

  double _translateX(double x, Size source, Size target) {
    switch (imageRotation) {
      case InputImageRotation.rotation90deg:
        return x * target.width / source.height;
      case InputImageRotation.rotation270deg:
        return target.width - x * target.width / source.height;
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        return x * target.width / source.width;
    }
  }

  double _translateY(double y, Size source, Size target) {
    switch (imageRotation) {
      case InputImageRotation.rotation90deg:
      case InputImageRotation.rotation270deg:
        return y * target.height / source.width;
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        return y * target.height / source.height;
    }
  }

  @override
  bool shouldRepaint(covariant DeviationSkeletonPainter oldDelegate) {
    return oldDelegate.pose != pose ||
        oldDelegate.imageSize != imageSize ||
        oldDelegate.imageRotation != imageRotation ||
        oldDelegate.deviations != deviations ||
        oldDelegate.isGoodForm != isGoodForm ||
        oldDelegate.mirrorHorizontally != mirrorHorizontally;
  }
}
