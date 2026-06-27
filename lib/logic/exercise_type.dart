enum ExerciseType {
  squat,
  pushup,
  deadlift;

  String get displayName {
    switch (this) {
      case ExerciseType.squat:
        return 'Squat';
      case ExerciseType.pushup:
        return 'Push-up';
      case ExerciseType.deadlift:
        return 'Deadlift';
    }
  }

  String get shortName {
    switch (this) {
      case ExerciseType.squat:
        return 'SQ';
      case ExerciseType.pushup:
        return 'PU';
      case ExerciseType.deadlift:
        return 'DL';
    }
  }

  String get downLabel {
    switch (this) {
      case ExerciseType.squat:
        return 'squats_down';
      case ExerciseType.pushup:
        return 'pushups_down';
      case ExerciseType.deadlift:
        return 'deadlift_down';
    }
  }

  String get upLabel {
    switch (this) {
      case ExerciseType.squat:
        return 'squats_up';
      case ExerciseType.pushup:
        return 'pushups_up';
      case ExerciseType.deadlift:
        return 'deadlift_up';
    }
  }

  String get assetPrefix {
    switch (this) {
      case ExerciseType.squat:
        return 'squat';
      case ExerciseType.pushup:
        return 'pushup';
      case ExerciseType.deadlift:
        return 'deadlift';
    }
  }

  static ExerciseType? fromModelLabel(String label) {
    final normalized = label.toLowerCase().replaceAll('_', '');
    if (normalized.contains('squat')) {
      return ExerciseType.squat;
    }
    if (normalized.contains('pushup') || normalized.contains('push')) {
      return ExerciseType.pushup;
    }
    if (normalized.contains('deadlift')) {
      return ExerciseType.deadlift;
    }
    return null;
  }
}
