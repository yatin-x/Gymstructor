import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/services/badge_engine.dart';

WorkoutSession set_({
  required ExerciseType exercise,
  required int reps,
  int? goodReps,
}) =>
    WorkoutSession(
      exercise: exercise,
      reps: reps,
      goodReps: goodReps ?? reps,
      formScore: 80,
      startedAt: DateTime(2026, 7, 28, 12),
      endedAt: DateTime(2026, 7, 28, 12, 5),
    );

BadgeStats stats({
  int totalReps = 0,
  int totalSets = 0,
  Set<ExerciseType> attempted = const {},
  int streak = 0,
  int level = 1,
  int goalsCompleted = 0,
}) =>
    BadgeStats(
      totalReps: totalReps,
      totalSets: totalSets,
      exercisesAttempted: attempted,
      currentStreak: streak,
      level: level,
      goalsCompleted: goalsCompleted,
    );

void main() {
  group('BadgeEngine.evaluate', () {
    test('first_set fires on first completed set', () {
      final earned = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(totalSets: 1),
        justSaved: set_(exercise: ExerciseType.squat, reps: 10),
      );
      expect(earned, contains('first_set'));
    });

    test('does not re-fire an already-earned badge', () {
      final earned = BadgeEngine.evaluate(
        alreadyEarned: {'first_set'},
        stats: stats(totalSets: 5),
        justSaved: set_(exercise: ExerciseType.squat, reps: 10),
      );
      expect(earned, isNot(contains('first_set')));
    });

    test('reps_100 fires at the 100 threshold', () {
      final earned = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(totalReps: 100, totalSets: 10),
        justSaved: set_(exercise: ExerciseType.squat, reps: 10),
      );
      expect(earned, containsAll(['reps_100', 'first_set']));
      expect(earned, isNot(contains('reps_500')));
    });

    test('perfect_form requires all-good and min reps', () {
      final perfect = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(totalSets: 1),
        justSaved: set_(exercise: ExerciseType.squat, reps: 8, goodReps: 8),
      );
      expect(perfect, contains('perfect_form'));

      final notEnough = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(totalSets: 1),
        justSaved: set_(exercise: ExerciseType.squat, reps: 5, goodReps: 5),
      );
      expect(notEnough, isNot(contains('perfect_form')));

      final notAllGood = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(totalSets: 1),
        justSaved: set_(exercise: ExerciseType.squat, reps: 8, goodReps: 7),
      );
      expect(notAllGood, isNot(contains('perfect_form')));
    });

    test('three_exercises needs all three types', () {
      final two = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(
            attempted: {ExerciseType.squat, ExerciseType.pushup}, totalSets: 2),
        justSaved: set_(exercise: ExerciseType.squat, reps: 10),
      );
      expect(two, isNot(contains('three_exercises')));

      final three = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(
            attempted: ExerciseType.values.toSet(), totalSets: 3),
        justSaved: set_(exercise: ExerciseType.deadlift, reps: 10),
      );
      expect(three, contains('three_exercises'));
    });

    test('streak_7 and level_5 and first_goal triggers', () {
      final earned = BadgeEngine.evaluate(
        alreadyEarned: {},
        stats: stats(streak: 7, level: 5, goalsCompleted: 1, totalSets: 1),
        justSaved: set_(exercise: ExerciseType.squat, reps: 10),
      );
      expect(earned, containsAll(['streak_7', 'level_5', 'first_goal']));
    });
  });
}
