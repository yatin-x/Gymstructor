import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../logic/exercise_type.dart';

/// Manages user goals and advances their progress as sets are completed.
class GoalsService extends ChangeNotifier {
  GoalsService(this._repo);

  final DataRepository _repo;

  List<Goal> goals = [];
  bool loading = false;
  String? error;

  /// Number of goals newly marked complete by the most recent
  /// [applySetProgress] call (used by the gamification service for badges/XP).
  int lastCompletedCount = 0;

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      goals = await _repo.getGoals();
    } catch (e) {
      error = 'Could not load goals';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> addGoal(
    ExerciseType exercise,
    String title,
    int targetReps,
  ) async {
    try {
      final goal = Goal(
        exercise: exercise,
        title: title.trim().isEmpty
            ? '${exercise.displayName} goal'
            : title.trim(),
        targetReps: targetReps,
      );
      final id = await _repo.insertGoal(goal);
      goals = [...goals, goal.copyWith(id: id)];
      notifyListeners();
    } catch (e) {
      error = 'Could not add goal';
      notifyListeners();
    }
  }

  Future<void> deleteGoal(int id) async {
    try {
      await _repo.deleteGoal(id);
      goals = goals.where((g) => g.id != id).toList();
      notifyListeners();
    } catch (e) {
      error = 'Could not delete goal';
      notifyListeners();
    }
  }

  /// Advances matching goals by the reps in a completed set. Returns the
  /// number of goals that were newly completed by this set.
  Future<int> applySetProgress(WorkoutSession session) async {
    var completedNow = 0;
    final updated = <Goal>[];
    for (final goal in goals) {
      if (goal.id == null || goal.completed || goal.exercise != session.exercise) {
        updated.add(goal);
        continue;
      }
      final newReps = goal.currentReps + session.reps;
      final nowCompleted = newReps >= goal.targetReps;
      if (nowCompleted) completedNow++;
      final next = goal.copyWith(
        currentReps: newReps,
        completed: nowCompleted,
        completedAt: nowCompleted ? DateTime.now() : goal.completedAt,
      );
      try {
        await _repo.updateGoal(next);
      } catch (_) {
        // Keep local progress even if the remote update failed.
      }
      updated.add(next);
    }
    goals = updated;
    lastCompletedCount = completedNow;
    notifyListeners();
    return completedNow;
  }
}
