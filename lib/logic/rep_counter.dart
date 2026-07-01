import '../ml/angle_calculator.dart';
import 'exercise_type.dart';

class RepCounter {
  RepCounter({
    required this.exercise,
    required this.bottomAngle,
    required this.topAngle,
  });

  final ExerciseType exercise;
  final double bottomAngle;
  final double topAngle;

  int reps = 0;
  String phase = 'unknown';
  bool bottomReached = false;

  String update(String prediction, PoseFeatures features) {
    final primaryAngle = _primaryAngle(features);
    final reachedBottom =
        prediction == exercise.downLabel && primaryAngle <= bottomAngle;
    final reachedTop =
        prediction == exercise.upLabel && primaryAngle >= topAngle;

    if (reachedBottom) {
      bottomReached = true;
      phase = 'down';
    } else if (reachedTop && bottomReached) {
      reps += 1;
      bottomReached = false;
      phase = 'up';
    } else if (reachedTop) {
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
