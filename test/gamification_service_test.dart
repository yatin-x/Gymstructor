import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/data/in_memory_repository.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/services/gamification_service.dart';

WorkoutSession makeSet({
  ExerciseType exercise = ExerciseType.squat,
  int reps = 12,
  int goodReps = 11,
}) =>
    WorkoutSession(
      exercise: exercise,
      reps: reps,
      goodReps: goodReps,
      formScore: 80,
      startedAt: DateTime.now().subtract(const Duration(minutes: 2)),
      endedAt: DateTime.now(),
    );

void main() {
  group('GamificationService.onSetCompleted', () {
    test('first set awards XP, starts streak, and earns first_set badge',
        () async {
      final repo = InMemoryRepository();
      await repo.upsertProfile(const Profile(id: 'u1'));
      final service = GamificationService(repo);
      await service.load();

      final award = await service.onSetCompleted(
        makeSet(),
        totalReps: 12,
        totalSets: 1,
        exercisesAttempted: {ExerciseType.squat},
        goalsCompleted: 0,
      );

      // set XP 59 + streak 10 + first_set badge 25 = 94
      expect(award.xpGained, 94);
      expect(award.streakNow, 1);
      expect(award.newBadges.map((b) => b.key), contains('first_set'));
      expect(service.profile!.xp, 94);
      expect(service.profile!.currentStreak, 1);
    });

    test('second set same day does not re-award the streak bonus', () async {
      final repo = InMemoryRepository();
      await repo.upsertProfile(const Profile(id: 'u1'));
      final service = GamificationService(repo);
      await service.load();

      // Use sets with 0 good reps so no good-rep challenge fires; reps stay
      // under the 30-rep daily target, so only set XP is ever awarded.
      await service.onSetCompleted(
        makeSet(reps: 10, goodReps: 0),
        totalReps: 10,
        totalSets: 1,
        exercisesAttempted: {ExerciseType.squat},
        goalsCompleted: 0,
      );
      final first = service.profile!.xp;

      final second = await service.onSetCompleted(
        makeSet(reps: 10, goodReps: 0),
        totalReps: 20,
        totalSets: 2,
        exercisesAttempted: {ExerciseType.squat},
        goalsCompleted: 0,
      );
      // Set XP only: 20 base + 10*2 = 40. No streak bonus, no new badge.
      expect(second.xpGained, 40);
      expect(service.profile!.xp, first + 40);
      expect(service.profile!.currentStreak, 1);
    });

    test('daily challenge completes and awards XP', () async {
      final repo = InMemoryRepository();
      await repo.upsertProfile(const Profile(id: 'u1'));
      final service = GamificationService(repo);
      await service.load();

      // A 30-rep set completes daily_reps_30 (target 30, +30 XP).
      final award = await service.onSetCompleted(
        makeSet(reps: 30, goodReps: 0),
        totalReps: 30,
        totalSets: 1,
        exercisesAttempted: {ExerciseType.squat},
        goalsCompleted: 0,
      );
      final keys = award.completedChallenges.map((c) => c.key).toSet();
      expect(keys, contains('daily_reps_30'));
      // Only 1 set completed, so daily_sets_3 (target 3) must NOT complete.
      expect(keys, isNot(contains('daily_sets_3')));
    });

    test('goal completion adds goal XP', () async {
      final repo = InMemoryRepository();
      await repo.upsertProfile(const Profile(id: 'u1'));
      final service = GamificationService(repo);
      await service.load();

      final award = await service.onSetCompleted(
        makeSet(),
        totalReps: 12,
        totalSets: 1,
        exercisesAttempted: {ExerciseType.squat},
        goalsCompleted: 2,
      );
      // 2 goals * 50 = 100 goal XP included.
      expect(award.xpGained, greaterThanOrEqualTo(100));
      expect(award.goalsCompleted, 2);
    });

    test('perfect-form badge and xp accumulate to level up', () async {
      final repo = InMemoryRepository();
      // Start near level 2 threshold (100 XP).
      await repo.upsertProfile(const Profile(id: 'u1', xp: 90, level: 1));
      final service = GamificationService(repo);
      await service.load();

      final award = await service.onSetCompleted(
        makeSet(reps: 8, goodReps: 8),
        totalReps: 8,
        totalSets: 1,
        exercisesAttempted: {ExerciseType.squat},
        goalsCompleted: 0,
      );
      expect(award.newBadges.map((b) => b.key), contains('perfect_form'));
      expect(service.profile!.xp, greaterThan(90));
      expect(service.profile!.level, greaterThanOrEqualTo(2));
      expect(award.leveledUp, isTrue);
    });
  });
}
