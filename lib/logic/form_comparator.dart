import '../ml/angle_calculator.dart';
import 'form_reference.dart';

class JointDeviation {
  const JointDeviation({
    required this.joint,
    required this.actualAngle,
    required this.expected,
    required this.isCorrect,
  });

  final String joint;
  final double actualAngle;
  final JointAngleRange expected;
  final bool isCorrect;
}

class FormComparator {
  /// Evaluates joint deviations by comparing live angles to reference ranges.
  /// 
  /// [angles] must come from the SAME feature-extraction function your
  /// classifier/phase model use. This uses PoseFeatures which contains
  /// all the angle values computed by AngleCalculator.fromPose.
  static List<JointDeviation> evaluate({
    required String exercise,
    required String phase,
    required PoseFeatures features,
  }) {
    final phaseRanges = FormReference.getRangesFor(exercise, phase);
    if (phaseRanges == null) {
      return [];
    }

    final angleMap = _featuresToAngleMap(features);
    final deviations = <JointDeviation>[];

    for (final entry in angleMap.entries) {
      final range = phaseRanges[entry.key];
      if (range == null) {
        continue;
      }

      final isCorrect = range.contains(entry.value);
      deviations.add(JointDeviation(
        joint: entry.key,
        actualAngle: entry.value,
        expected: range,
        isCorrect: isCorrect,
      ));
    }

    return deviations;
  }

  /// Converts PoseFeatures to a Map<String, double> keyed by readable joint names.
  /// This ensures we use the exact same angle calculations as the classifier/phase model.
  static Map<String, double> _featuresToAngleMap(PoseFeatures features) {
    return {
      'left_knee': features.leftKneeAngle,
      'right_knee': features.rightKneeAngle,
      'left_hip': features.leftHipAngle,
      'right_hip': features.rightHipAngle,
      'left_elbow': features.leftElbowAngle,
      'right_elbow': features.rightElbowAngle,
      'spine': features.spineAngle,
    };
  }
}
