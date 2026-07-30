import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../logic/exercise_type.dart';

/// Holds workout-session data (recent sets, best reps per exercise) for the
/// Records and Insights screens. Errors are surfaced via [error] while the
/// last-good data is kept, so the UI degrades gracefully offline.
class SessionService extends ChangeNotifier {
  SessionService(this._repo);

  final DataRepository _repo;

  static const int recentLimit = 50;

  List<WorkoutSession> recent = [];
  Map<ExerciseType, int> bestReps = {};
  bool loading = false;
  String? error;

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      recent = await _repo.recentSessions(limit: recentLimit);
      bestReps = await _repo.bestRepsByExercise();
    } catch (e) {
      debugPrint('SessionService.refresh failed: $e');
      error = 'Could not load sessions';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Persists a completed set and updates local state. Returns the new id, or
  /// null if the save failed (the set is then kept only in memory).
  Future<int?> saveSet(WorkoutSession session) async {
    try {
      final id = await _repo.insertSession(session);
      recent = [session.copyWith(id: id), ...recent];
      if (recent.length > recentLimit) {
        recent = recent.take(recentLimit).toList();
      }
      final best = bestReps[session.exercise] ?? 0;
      if (session.reps > best) {
        bestReps = {...bestReps, session.exercise: session.reps};
      }
      notifyListeners();
      return id;
    } catch (e) {
      debugPrint('SessionService.saveSet failed: $e');
      error = 'Could not save set';
      notifyListeners();
      return null;
    }
  }

  /// Deletes a saved set and reloads bests so personal records stay accurate.
  Future<bool> deleteSession(int id) async {
    try {
      await _repo.deleteSession(id);
      recent = [for (final s in recent) if (s.id != id) s];
      bestReps = await _repo.bestRepsByExercise();
      error = null;
      notifyListeners();
      return true;
    } catch (e) {
      error = 'Could not delete set';
      notifyListeners();
      return false;
    }
  }

  /// Highest-rep session for [exercise] among loaded recent sets, if any.
  WorkoutSession? bestSessionFor(ExerciseType exercise) {
    WorkoutSession? best;
    for (final s in recent) {
      if (s.exercise != exercise) continue;
      if (best == null || s.reps > best.reps) best = s;
    }
    return best;
  }
}
