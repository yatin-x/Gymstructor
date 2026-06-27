import '../ml/angle_calculator.dart';
import 'exercise_type.dart';

class FormFeedback {
  const FormFeedback({
    required this.isGood,
    required this.message,
  });

  final bool isGood;
  final String message;
}

class FormChecker {
  const FormChecker();

  FormFeedback check(
    ExerciseType exercise,
    PoseFeatures features,
    String phase,
  ) {
    switch (exercise) {
      case ExerciseType.squat:
        return _checkSquat(features, phase);
      case ExerciseType.pushup:
        return _checkPushup(features, phase);
      case ExerciseType.deadlift:
        return _checkDeadlift(features, phase);
    }
  }

  FormFeedback _checkSquat(PoseFeatures features, String phase) {
    if (features.spineAngle > 35.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Keep chest tall',
      );
    }

    if (features.kneeSymmetry > 18.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Balance both knees',
      );
    }

    if (phase == 'down' && features.avgKneeAngle > 105.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Go deeper',
      );
    }

    return const FormFeedback(
      isGood: true,
      message: 'Good squat',
    );
  }

  FormFeedback _checkPushup(PoseFeatures features, String phase) {
    if (features.elbowSymmetry > 22.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Even out both arms',
      );
    }

    if (features.leftHipAngle < 150.0 || features.rightHipAngle < 150.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Keep a straight plank',
      );
    }

    if (phase == 'down' && features.avgElbowAngle > 110.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Lower your chest',
      );
    }

    return const FormFeedback(
      isGood: true,
      message: 'Good push-up',
    );
  }

  FormFeedback _checkDeadlift(PoseFeatures features, String phase) {
    if (features.hipSymmetry > 20.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Hinge evenly',
      );
    }

    if (phase == 'down' && features.avgKneeAngle < 115.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Push hips back',
      );
    }

    if (phase == 'down' && features.avgHipAngle > 100.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Hinge deeper',
      );
    }

    if (features.spineAngle > 70.0) {
      return const FormFeedback(
        isGood: false,
        message: 'Brace your back',
      );
    }

    return const FormFeedback(
      isGood: true,
      message: 'Good deadlift',
    );
  }
}
