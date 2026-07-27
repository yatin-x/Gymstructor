import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

class PoseOverlayPainter extends CustomPainter {
  PoseOverlayPainter({
    required this.pose,
    required this.imageSize,
    required this.imageRotation,
    required this.correctedLandmarks,
    required this.isGoodForm,
    required this.mirrorHorizontally,
  });

  final Pose? pose;
  final Size? imageSize;
  final InputImageRotation imageRotation;
  final Map<PoseLandmarkType, Offset> correctedLandmarks;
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

  @override
  void paint(Canvas canvas, Size size) {
    final currentPose = pose;
    final currentImageSize = imageSize;
    if (currentPose == null || currentImageSize == null) {
      return;
    }

    final detectedColor =
        isGoodForm ? const Color(0xFF2EE66B) : const Color(0xFFFF4D4D);
    final detectedPoints = _translatedPosePoints(
      currentPose,
      currentImageSize,
      size,
    );
    _drawSkeleton(
      canvas,
      detectedPoints,
      Paint()
        ..color = detectedColor
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
      Paint()..color = detectedColor,
      4,
    );

    if (correctedLandmarks.isEmpty) {
      return;
    }

    final correctedColor = const Color(0xFF2EE66B).withValues(alpha: 0.82);
    final correctedPoints = correctedLandmarks.map(
      (type, point) => MapEntry(
        type,
        _translatePoint(point, currentImageSize, size),
      ),
    );
    _drawSkeleton(
      canvas,
      correctedPoints,
      Paint()
        ..color = correctedColor
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
      Paint()
        ..color = correctedColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
      6,
    );
  }

  Map<PoseLandmarkType, Offset> _translatedPosePoints(
    Pose pose,
    Size source,
    Size target,
  ) {
    final points = <PoseLandmarkType, Offset>{};
    for (final entry in pose.landmarks.entries) {
      if (entry.value.likelihood < 0.10) {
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
  bool shouldRepaint(covariant PoseOverlayPainter oldDelegate) {
    return oldDelegate.pose != pose ||
        oldDelegate.imageSize != imageSize ||
        oldDelegate.imageRotation != imageRotation ||
        oldDelegate.correctedLandmarks != correctedLandmarks ||
        oldDelegate.isGoodForm != isGoodForm ||
        oldDelegate.mirrorHorizontally != mirrorHorizontally;
  }
}
