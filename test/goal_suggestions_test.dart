import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/services/goal_suggestions.dart';

void main() {
  group('GoalSuggestions.fromBests', () {
    test('suggests beat-best targets from known bests', () {
      final suggestions = GoalSuggestions.fromBests(
        bestReps: {
          ExerciseType.squat: 12,
          ExerciseType.pushup: 8,
        },
        activeGoals: const [],
      );
      expect(suggestions, isNotEmpty);
      expect(
        suggestions.any(
          (s) => s.exercise == ExerciseType.squat && s.targetReps == 14,
        ),
        isTrue,
      );
    });

    test('skips duplicates of active goals', () {
      final suggestions = GoalSuggestions.fromBests(
        bestReps: {ExerciseType.squat: 12},
        activeGoals: const [
          Goal(
            exercise: ExerciseType.squat,
            title: 'Existing',
            targetReps: 14,
          ),
        ],
      );
      expect(
        suggestions.any(
          (s) => s.exercise == ExerciseType.squat && s.targetReps == 14,
        ),
        isFalse,
      );
    });

    test('cold start offers a starter squat goal', () {
      final suggestions = GoalSuggestions.fromBests(
        bestReps: const {},
        activeGoals: const [],
      );
      expect(suggestions, isNotEmpty);
      expect(suggestions.first.exercise, ExerciseType.squat);
      expect(suggestions.first.targetReps, 20);
    });
  });
}
