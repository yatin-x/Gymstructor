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

  List<WorkoutSession> recent = [];
  Map<ExerciseType, int> bestReps = {};
  bool loading = false;
  String? error;

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      recent = await _repo.recentSessions();
      bestReps = await _repo.bestRepsByExercise();
    } catch (e) {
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
      final best = bestReps[session.exercise] ?? 0;
      if (session.reps > best) {
        bestReps = {...bestReps, session.exercise: session.reps};
      }
      notifyListeners();
      return id;
    } catch (e) {
      error = 'Could not save set';
      notifyListeners();
      return null;
    }
  }
}
