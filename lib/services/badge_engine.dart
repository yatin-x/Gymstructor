import '../data/models.dart';
import '../logic/exercise_type.dart';

/// Aggregate stats used to evaluate badge triggers. Assembled by the
/// gamification service from cheap repository aggregates plus the just-saved
/// set.
class BadgeStats {
  const BadgeStats({
    required this.totalReps,
    required this.totalSets,
    required this.exercisesAttempted,
    required this.currentStreak,
    required this.level,
    required this.goalsCompleted,
  });

  final int totalReps;
  final int totalSets;
  final Set<ExerciseType> exercisesAttempted;
  final int currentStreak;
  final int level;
  final int goalsCompleted;
}

/// Pure badge-trigger logic. Given which badges are already earned and the
/// current stats, returns only the *newly* earned badge keys. Never re-fires
/// a badge the user already has.
class BadgeEngine {
  BadgeEngine._();

  static const int perfectFormMinReps = 8;

  static Set<String> evaluate({
    required Set<String> alreadyEarned,
    required BadgeStats stats,
    required WorkoutSession justSaved,
  }) {
    final earned = <String>{};

    void award(String key, bool condition) {
      if (condition && !alreadyEarned.contains(key)) earned.add(key);
    }

    award('first_set', stats.totalSets >= 1);
    award('reps_100', stats.totalReps >= 100);
    award('reps_500', stats.totalReps >= 500);
    award('streak_7', stats.currentStreak >= 7);
    award(
      'perfect_form',
      justSaved.reps >= perfectFormMinReps &&
          justSaved.reps > 0 &&
          justSaved.goodReps == justSaved.reps,
    );
    award('three_exercises', stats.exercisesAttempted.length >= 3);
    award('first_goal', stats.goalsCompleted >= 1);
    award('level_5', stats.level >= 5);

    return earned;
  }
}
