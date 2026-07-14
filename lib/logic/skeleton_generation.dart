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

class LocalCorrectFormSkeletonGenerator implements CorrectFormSkeletonGenerator {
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
