class JointAngleRange {
  const JointAngleRange(this.min, this.max);

  final double min;
  final double max;

  bool contains(double angle) => angle >= min && angle <= max;
}

class FormReference {
  // exercise -> phase -> joint -> acceptable angle range
  static const Map<String, Map<String, Map<String, JointAngleRange>>> ranges = {
    'squat': {
      'squats_down': {
        'left_knee': JointAngleRange(90, 110),
        'right_knee': JointAngleRange(90, 110),
        'left_hip': JointAngleRange(70, 100),
        'right_hip': JointAngleRange(70, 100),
        'spine': JointAngleRange(0, 35),
      },
      'squats_up': {
        'left_knee': JointAngleRange(155, 180),
        'right_knee': JointAngleRange(155, 180),
        'left_hip': JointAngleRange(160, 180),
        'right_hip': JointAngleRange(160, 180),
        'spine': JointAngleRange(0, 35),
      },
    },
    'deadlift': {
      'deadlift_down': {
        'left_hip': JointAngleRange(45, 80),
        'right_hip': JointAngleRange(45, 80),
        'left_knee': JointAngleRange(90, 130),
        'right_knee': JointAngleRange(90, 130),
        'spine': JointAngleRange(0, 70),
      },
      'deadlift_up': {
        'left_hip': JointAngleRange(165, 180),
        'right_hip': JointAngleRange(165, 180),
        'spine': JointAngleRange(0, 70),
      },
    },
    'pushup': {
      'pushups_down': {
        'left_elbow': JointAngleRange(70, 110),
        'right_elbow': JointAngleRange(70, 110),
      },
      'pushups_up': {
        'left_elbow': JointAngleRange(145, 180),
        'right_elbow': JointAngleRange(145, 180),
      },
    },
  };

  static Map<String, JointAngleRange>? getRangesFor(
    String exercise,
    String phase,
  ) {
    return ranges[exercise]?[phase];
  }
}
