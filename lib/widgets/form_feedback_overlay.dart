import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../logic/exercise_type.dart';
import '../logic/form_comparator.dart';
import '../ml/angle_calculator.dart';
import 'deviation_skeleton_painter.dart';

class FormFeedbackOverlay extends StatelessWidget {
  const FormFeedbackOverlay({
    super.key,
    required this.pose,
    required this.imageSize,
    required this.imageRotation,
    required this.exercise,
    required this.phase,
    required this.features,
    required this.isGoodForm,
    required this.mirrorHorizontally,
  });

  final Pose? pose;
  final Size? imageSize;
  final InputImageRotation imageRotation;
  final ExerciseType exercise;
  final String phase;
  final PoseFeatures? features;
  final bool isGoodForm;
  final bool mirrorHorizontally;

  @override
  Widget build(BuildContext context) {
    if (pose == null) {
      return const SizedBox.shrink();
    }

    final currentFeatures = features;
    final deviations = currentFeatures == null
        ? const <JointDeviation>[]
        : FormComparator.evaluate(
            exercise: exercise.name,
            phase: phase,
            features: currentFeatures,
          );

    return CustomPaint(
      painter: DeviationSkeletonPainter(
        pose: pose,
        imageSize: imageSize,
        imageRotation: imageRotation,
        deviations: deviations,
        isGoodForm: isGoodForm,
        mirrorHorizontally: mirrorHorizontally,
      ),
      child: const SizedBox.expand(),
    );
  }
}
