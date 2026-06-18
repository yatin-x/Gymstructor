import '../ml/angle_calculator.dart';

class FormFeedback {
  const FormFeedback({
    required this.isGood,
    required this.message,
  });

  final bool isGood;
  final String message;
}

class FormChecker {
  const FormChecker({
    this.maxSpineAngle = 35.0,
    this.maxKneeSymmetry = 18.0,
    this.targetDepthAngle = 105.0,
  });

  final double maxSpineAngle;
  final double maxKneeSymmetry;
  final double targetDepthAngle;

  FormFeedback check(SquatFeatures features, String phase) {
    if (features.spineAngle > maxSpineAngle) {
      return const FormFeedback(
        isGood: false,
        message: 'Keep chest tall',
      );
    }

    if (features.kneeSymmetry > maxKneeSymmetry) {
      return const FormFeedback(
        isGood: false,
        message: 'Balance both knees',
      );
    }

    if (phase == 'down' && features.avgKneeAngle > targetDepthAngle) {
      return const FormFeedback(
        isGood: false,
        message: 'Go deeper',
      );
    }

    return const FormFeedback(
      isGood: true,
      message: 'Good form',
    );
  }
}
