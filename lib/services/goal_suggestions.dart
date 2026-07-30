import '../data/models.dart';
import '../logic/exercise_type.dart';

class GoalSuggestion {
  const GoalSuggestion({
    required this.exercise,
    required this.title,
    required this.targetReps,
  });

  final ExerciseType exercise;
  final String title;
  final int targetReps;
}

/// Builds short, actionable goal suggestions from personal bests.
class GoalSuggestions {
  GoalSuggestions._();

  /// Returns up to [limit] suggestions. Skips targets that already exist as
  /// active goals for the same exercise and target.
  static List<GoalSuggestion> fromBests({
    required Map<ExerciseType, int> bestReps,
    required List<Goal> activeGoals,
    int limit = 3,
  }) {
    final existing = <String>{
      for (final g in activeGoals)
        if (!g.completed) '${g.exercise.name}:${g.targetReps}',
    };

    final out = <GoalSuggestion>[];

    for (final exercise in ExerciseType.values) {
      final best = bestReps[exercise] ?? 0;
      if (best <= 0) continue;
      final target = best + 2;
      final key = '${exercise.name}:$target';
      if (existing.contains(key)) continue;
      out.add(
        GoalSuggestion(
          exercise: exercise,
          title: 'Beat your ${exercise.displayName.toLowerCase()} best',
          targetReps: target,
        ),
      );
      if (out.length >= limit) return out;
    }

    // Volume-style fallback when few bests exist.
    for (final exercise in ExerciseType.values) {
      if (out.length >= limit) break;
      final best = bestReps[exercise] ?? 0;
      final target = best <= 0 ? 20 : (best * 1.25).round().clamp(20, 999);
      final key = '${exercise.name}:$target';
      if (existing.contains(key)) continue;
      if (out.any((s) => s.exercise == exercise && s.targetReps == target)) {
        continue;
      }
      out.add(
        GoalSuggestion(
          exercise: exercise,
          title: best <= 0
              ? 'First ${exercise.displayName.toLowerCase()} milestone'
              : '${exercise.displayName} volume push',
          targetReps: target,
        ),
      );
    }

    // Cold-start: no sessions yet — offer a starter squat goal.
    if (out.isEmpty && !existing.contains('squat:20')) {
      out.add(
        const GoalSuggestion(
          exercise: ExerciseType.squat,
          title: 'First squat milestone',
          targetReps: 20,
        ),
      );
    }

    return out.take(limit).toList();
  }
}
