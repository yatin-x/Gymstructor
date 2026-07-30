import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../logic/exercise_type.dart';
import 'focus_goal_store.dart';

/// Manages user goals and advances their progress as sets are completed.
class GoalsService extends ChangeNotifier {
  GoalsService(
    this._repo, {
    FocusGoalStore? focusStore,
  }) : _focusStore = focusStore ?? SharedPreferencesFocusGoalStore();

  final DataRepository _repo;
  final FocusGoalStore _focusStore;

  List<Goal> goals = [];
  int? focusGoalId;
  bool loading = false;
  String? error;

  /// Number of goals newly marked complete by the most recent
  /// [applySetProgress] call (used by the gamification service for badges/XP).
  int lastCompletedCount = 0;

  List<Goal> get activeGoals =>
      [for (final g in goals) if (!g.completed) g];

  List<Goal> get completedGoals =>
      [for (final g in goals) if (g.completed) g];

  Goal? get focusGoal {
    final id = focusGoalId;
    if (id == null) return null;
    for (final g in activeGoals) {
      if (g.id == id) return g;
    }
    return null;
  }

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      goals = await _repo.getGoals();
      focusGoalId = await _focusStore.getFocusGoalId();
      await _sanitizeFocus();
    } catch (e) {
      debugPrint('GoalsService.refresh failed: $e');
      error = 'Could not load goals';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Returns the new goal id, or null on failure.
  Future<int?> addGoal(
    ExerciseType exercise,
    String title,
    int targetReps, {
    bool setAsFocus = false,
  }) async {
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
      if (setAsFocus || focusGoalId == null) {
        await setFocusGoal(id);
      } else {
        notifyListeners();
      }
      return id;
    } catch (e) {
      debugPrint('GoalsService.addGoal failed: $e');
      error = 'Could not add goal';
      notifyListeners();
      return null;
    }
  }

  Future<void> setFocusGoal(int id) async {
    focusGoalId = id;
    await _focusStore.setFocusGoalId(id);
    notifyListeners();
  }

  Future<void> clearFocus() async {
    focusGoalId = null;
    await _focusStore.setFocusGoalId(null);
    notifyListeners();
  }

  Future<void> deleteGoal(int id) async {
    try {
      await _repo.deleteGoal(id);
      goals = goals.where((g) => g.id != id).toList();
      if (focusGoalId == id) {
        await _pickDefaultFocus();
      } else {
        notifyListeners();
      }
    } catch (e) {
      debugPrint('GoalsService.deleteGoal failed: $e');
      error = 'Could not delete goal';
      notifyListeners();
    }
  }

  /// Advances matching goals by the reps in a completed set. Returns the
  /// number of goals that were newly completed by this set.
  Future<int> applySetProgress(WorkoutSession session) async {
    var completedNow = 0;
    final updated = <Goal>[];
    var focusCompleted = false;
    for (final goal in goals) {
      if (goal.id == null || goal.completed || goal.exercise != session.exercise) {
        updated.add(goal);
        continue;
      }
      final newReps = goal.currentReps + session.reps;
      final nowCompleted = newReps >= goal.targetReps;
      if (nowCompleted) {
        completedNow++;
        if (goal.id == focusGoalId) focusCompleted = true;
      }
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
    if (focusCompleted) {
      await _pickDefaultFocus();
    } else {
      notifyListeners();
    }
    return completedNow;
  }

  Future<void> _sanitizeFocus() async {
    if (focusGoalId == null) {
      await _pickDefaultFocus(notify: false);
      return;
    }
    final stillActive = activeGoals.any((g) => g.id == focusGoalId);
    if (!stillActive) {
      await _pickDefaultFocus(notify: false);
    }
  }

  Future<void> _pickDefaultFocus({bool notify = true}) async {
    final next = activeGoals.isEmpty ? null : activeGoals.first.id;
    focusGoalId = next;
    await _focusStore.setFocusGoalId(next);
    if (notify) notifyListeners();
  }
}
