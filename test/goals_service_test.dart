import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/data/in_memory_repository.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/services/focus_goal_store.dart';
import 'package:squat_rep_counter_app/services/goals_service.dart';

void main() {
  group('GoalsService focus', () {
    test('addGoal sets focus and delete clears to next active', () async {
      final repo = InMemoryRepository();
      final store = MemoryFocusGoalStore();
      final service = GoalsService(repo, focusStore: store);

      final first = await service.addGoal(ExerciseType.squat, 'A', 20);
      final second = await service.addGoal(
        ExerciseType.pushup,
        'B',
        15,
        setAsFocus: false,
      );
      expect(first, isNotNull);
      expect(service.focusGoalId, first);

      await service.setFocusGoal(second!);
      expect(service.focusGoalId, second);

      await service.deleteGoal(second);
      expect(service.focusGoalId, first);
      expect(await store.getFocusGoalId(), first);
    });

    test('completing focus goal picks another active goal', () async {
      final repo = InMemoryRepository();
      final service = GoalsService(repo, focusStore: MemoryFocusGoalStore());

      final a = await service.addGoal(ExerciseType.squat, 'A', 10);
      await service.addGoal(ExerciseType.pushup, 'B', 20, setAsFocus: false);
      expect(service.focusGoalId, a);

      await service.applySetProgress(
        WorkoutSession(
          exercise: ExerciseType.squat,
          reps: 10,
          goodReps: 9,
          formScore: 80,
          startedAt: DateTime.now().subtract(const Duration(minutes: 1)),
          endedAt: DateTime.now(),
        ),
      );

      expect(service.focusGoal?.exercise, ExerciseType.pushup);
      expect(service.completedGoals.length, 1);
    });
  });
}
