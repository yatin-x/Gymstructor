import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

class SkeletonReviewPainter extends CustomPainter {
  SkeletonReviewPainter({
    required this.userLandmarks,
    required this.correctLandmarks,
    required this.imageSize,
    required this.imageRotation,
  });

  final Map<PoseLandmarkType, Offset> userLandmarks;
  final Map<PoseLandmarkType, Offset> correctLandmarks;
  final Size imageSize;
  final InputImageRotation imageRotation;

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
    final userPoints = userLandmarks.map(
      (type, point) => MapEntry(type, _translatePoint(point, size)),
    );
    final correctPoints = correctLandmarks.map(
      (type, point) => MapEntry(type, _translatePoint(point, size)),
    );

    _drawSkeleton(
      canvas,
      userPoints,
      Paint()
        ..color = const Color(0xFFFF4D4D)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
      Paint()..color = const Color(0xFFFF4D4D),
      4,
    );
    _drawSkeleton(
      canvas,
      correctPoints,
      Paint()
        ..color = const Color(0xFF2EE66B)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
      Paint()
        ..color = const Color(0xFF2EE66B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
      6,
    );
  }

  void _drawSkeleton(
    Canvas canvas,
    Map<PoseLandmarkType, Offset> points,
    Paint linePaint,
    Paint pointPaint,
    double pointRadius,
  ) {
    for (final connection in _connections) {
      final first = points[connection.$1];
      final second = points[connection.$2];
      if (first == null || second == null) {
        continue;
      }
      canvas.drawLine(first, second, linePaint);
    }

    for (final point in points.values) {
      canvas.drawCircle(point, pointRadius, pointPaint);
    }
  }

  Offset _translatePoint(Offset point, Size target) {
    final displaySource = switch (imageRotation) {
      InputImageRotation.rotation90deg ||
      InputImageRotation.rotation270deg =>
        Size(imageSize.height, imageSize.width),
      InputImageRotation.rotation0deg ||
      InputImageRotation.rotation180deg =>
        imageSize,
    };
    final fittedRect = _fittedPreviewRect(displaySource, target);
    return Offset(
      fittedRect.left + _translateX(point.dx, fittedRect.size),
      fittedRect.top + _translateY(point.dy, fittedRect.size),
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

  double _translateX(double x, Size target) {
    switch (imageRotation) {
      case InputImageRotation.rotation90deg:
        return x * target.width / imageSize.height;
      case InputImageRotation.rotation270deg:
        return target.width - x * target.width / imageSize.height;
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        return x * target.width / imageSize.width;
    }
  }

  double _translateY(double y, Size target) {
    switch (imageRotation) {
      case InputImageRotation.rotation90deg:
      case InputImageRotation.rotation270deg:
        return y * target.height / imageSize.width;
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        return y * target.height / imageSize.height;
    }
  }

  @override
  bool shouldRepaint(covariant SkeletonReviewPainter oldDelegate) {
    return oldDelegate.userLandmarks != userLandmarks ||
        oldDelegate.correctLandmarks != correctLandmarks ||
        oldDelegate.imageSize != imageSize ||
        oldDelegate.imageRotation != imageRotation;
  }
}
