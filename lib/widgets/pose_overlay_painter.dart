import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

class PoseOverlayPainter extends CustomPainter {
  PoseOverlayPainter({
    required this.pose,
    required this.imageSize,
    required this.imageRotation,
    required this.isFrontCamera,
    required this.isGoodForm,
  });

  final Pose? pose;
  final Size? imageSize;
  final InputImageRotation imageRotation;
  final bool isFrontCamera;
  final bool isGoodForm;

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

  @override
  void paint(Canvas canvas, Size size) {
    final currentPose = pose;
    final currentImageSize = imageSize;
    if (currentPose == null || currentImageSize == null) {
      return;
    }

    final color =
        isGoodForm ? const Color(0xFF2EE66B) : const Color(0xFFFF4D4D);
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final pointPaint = Paint()..color = color;

    for (final connection in _connections) {
      final first = currentPose.landmarks[connection.$1];
      final second = currentPose.landmarks[connection.$2];
      if (first == null || second == null) {
        continue;
      }

      canvas.drawLine(
        _translate(first, currentImageSize, size),
        _translate(second, currentImageSize, size),
        linePaint,
      );
    }

    for (final landmark in currentPose.landmarks.values) {
      if (landmark.likelihood < 0.35) {
        continue;
      }
      canvas.drawCircle(
        _translate(landmark, currentImageSize, size),
        4,
        pointPaint,
      );
    }
  }

  Offset _translate(
    PoseLandmark landmark,
    Size source,
    Size target,
  ) {
    return Offset(
      _translateX(landmark.x, source, target),
      _translateY(landmark.y, source, target),
    );
  }

  double _translateX(double x, Size source, Size target) {
    switch (imageRotation) {
      case InputImageRotation.rotation90deg:
        final translated = x * target.width / source.height;
        return isFrontCamera ? target.width - translated : translated;
      case InputImageRotation.rotation270deg:
        final translated = target.width - x * target.width / source.height;
        return isFrontCamera ? target.width - translated : translated;
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        final translated = x * target.width / source.width;
        return isFrontCamera ? target.width - translated : translated;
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
  bool shouldRepaint(covariant PoseOverlayPainter oldDelegate) {
    return oldDelegate.pose != pose ||
        oldDelegate.imageSize != imageSize ||
        oldDelegate.imageRotation != imageRotation ||
        oldDelegate.isFrontCamera != isFrontCamera ||
        oldDelegate.isGoodForm != isGoodForm;
  }
}
