import '../ml/angle_calculator.dart';
import 'exercise_type.dart';

class RepCounter {
  RepCounter({
    required this.exercise,
    required this.bottomAngle,
  });

  final ExerciseType exercise;
  final double bottomAngle;

  int reps = 0;
  String phase = 'unknown';
  bool bottomReached = false;

  String update(String prediction, PoseFeatures features) {
    final primaryAngle = _primaryAngle(features);

    if (prediction == exercise.downLabel && primaryAngle <= bottomAngle) {
      bottomReached = true;
      phase = 'down';
    } else if (prediction == exercise.upLabel && bottomReached) {
      reps += 1;
      bottomReached = false;
      phase = 'up';
    } else if (prediction == exercise.upLabel) {
      phase = 'up';
    } else if (prediction == exercise.downLabel) {
      phase = 'down';
    }

    return phase;
  }

  void reset() {
    reps = 0;
    phase = 'unknown';
    bottomReached = false;
  }

  double _primaryAngle(PoseFeatures features) {
    switch (exercise) {
      case ExerciseType.squat:
        return features.avgKneeAngle;
      case ExerciseType.pushup:
        return features.avgElbowAngle;
      case ExerciseType.deadlift:
        return features.avgHipAngle;
    }
  }
}
