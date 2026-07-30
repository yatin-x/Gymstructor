import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../logic/exercise_type.dart';
import 'models.dart' as models;
import 'repository.dart';

/// [DataRepository] backed by Supabase. The only file in the app that talks to
/// the postgrest API directly; all rows are scoped to the signed-in user and
/// protected server-side by RLS (`auth.uid() = user_id`).
class SupabaseRepository implements DataRepository {
  SupabaseRepository(this._client);

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('SupabaseRepository used with no signed-in user');
    }
    return user.id;
  }

  // --- Profile -------------------------------------------------------------

  @override
  Future<models.Profile?> getProfile() async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', _userId)
        .maybeSingle();
    if (row == null) return null;
    return models.Profile.fromMap(row);
  }

  @override
  Future<void> upsertProfile(models.Profile profile) async {
    // Always write under the signed-in user's id: accounts created before the
    // signup trigger existed have no profiles row, and the service falls back
    // to a Profile with an empty id, which is not a valid uuid.
    final map = profile.toMap()..['id'] = _userId;
    await _client.from('profiles').upsert(map);
  }

  // --- Sessions ------------------------------------------------------------

  @override
  Future<int> insertSession(models.WorkoutSession session) async {
    final map = session.toMap(_userId)..remove('id');
    final row =
        await _client.from('sessions').insert(map).select('id').single();
    return (row['id'] as num).toInt();
  }

  @override
  Future<void> deleteSession(int id) async {
    await _client
        .from('sessions')
        .delete()
        .eq('id', id)
        .eq('user_id', _userId);
  }

  @override
  Future<List<models.WorkoutSession>> recentSessions({int limit = 20}) async {
    final rows = await _client
        .from('sessions')
        .select()
        .eq('user_id', _userId)
        .order('ended_at', ascending: false)
        .limit(limit);
    return [for (final row in rows) models.WorkoutSession.fromMap(row)];
  }

  @override
  Future<Map<ExerciseType, int>> bestRepsByExercise() async {
    final best = <ExerciseType, int>{};
    for (final exercise in ExerciseType.values) {
      final rows = await _client
          .from('sessions')
          .select('reps')
          .eq('user_id', _userId)
          .eq('exercise', exercise.name)
          .order('reps', ascending: false)
          .limit(1);
      if (rows.isNotEmpty) {
        best[exercise] = (rows.first['reps'] as num).toInt();
      }
    }
    return best;
  }

  @override
  Future<int> totalReps() async {
    final rows =
        await _client.from('sessions').select('reps').eq('user_id', _userId);
    var sum = 0;
    for (final row in rows) {
      sum += (row['reps'] as num).toInt();
    }
    return sum;
  }

  @override
  Future<int> totalSets() async {
    final response = await _client
        .from('sessions')
        .select('id')
        .eq('user_id', _userId)
        .count(CountOption.exact);
    return response.count;
  }

  @override
  Future<Set<ExerciseType>> exercisesAttempted() async {
    final rows = await _client
        .from('sessions')
        .select('exercise')
        .eq('user_id', _userId);
    final attempted = <ExerciseType>{};
    for (final row in rows) {
      final e = ExerciseType.fromModelLabel(row['exercise'] as String);
      if (e != null) attempted.add(e);
    }
    return attempted;
  }

  // --- Goals ---------------------------------------------------------------

  @override
  Future<List<models.Goal>> getGoals() async {
    final rows = await _client
        .from('goals')
        .select()
        .eq('user_id', _userId)
        .order('created_at', ascending: true);
    return [for (final row in rows) models.Goal.fromMap(row)];
  }

  @override
  Future<int> insertGoal(models.Goal goal) async {
    final map = goal.toMap(_userId)..remove('id');
    final row = await _client.from('goals').insert(map).select('id').single();
    return (row['id'] as num).toInt();
  }

  @override
  Future<void> updateGoal(models.Goal goal) async {
    final id = goal.id;
    if (id == null) return;
    await _client
        .from('goals')
        .update(goal.toMap(_userId)..remove('id'))
        .eq('id', id)
        .eq('user_id', _userId);
  }

  @override
  Future<void> deleteGoal(int id) async {
    await _client.from('goals').delete().eq('id', id).eq('user_id', _userId);
  }

  // --- Badges --------------------------------------------------------------

  @override
  Future<List<models.Badge>> getBadgeCatalog() async {
    final rows = await _client.from('badges').select();
    return [for (final row in rows) models.Badge.fromMap(row)];
  }

  @override
  Future<Set<String>> getEarnedBadgeKeys() async {
    final rows = await _client
        .from('user_badges')
        .select('badge_key')
        .eq('user_id', _userId);
    return {for (final row in rows) row['badge_key'] as String};
  }

  @override
  Future<void> awardBadge(String key) async {
    await _client.from('user_badges').upsert(
      {'user_id': _userId, 'badge_key': key},
      onConflict: 'user_id,badge_key',
      ignoreDuplicates: true,
    );
  }

  // --- Challenges ----------------------------------------------------------

  @override
  Future<List<models.Challenge>> getChallengeCatalog() async {
    final rows = await _client.from('challenges').select();
    return [for (final row in rows) models.Challenge.fromMap(row)];
  }

  @override
  Future<List<models.ChallengeProgress>> getChallengeProgress({
    required DateTime dailyPeriodStart,
    required DateTime weeklyPeriodStart,
  }) async {
    final catalog = await getChallengeCatalog();
    final byKey = {for (final c in catalog) c.key: c};
    final rows = await _client
        .from('user_challenge_progress')
        .select()
        .eq('user_id', _userId)
        .inFilter('period_start', [
      _dateString(dailyPeriodStart),
      _dateString(weeklyPeriodStart),
    ]);
    final progress = <models.ChallengeProgress>[];
    for (final row in rows) {
      final challenge = byKey[row['challenge_key'] as String];
      if (challenge == null) continue;
      // Only keep the row matching the challenge's own cadence window.
      final expected = challenge.isDaily
          ? _dateString(dailyPeriodStart)
          : _dateString(weeklyPeriodStart);
      if (row['period_start'] as String != expected) continue;
      progress.add(models.ChallengeProgress(
        challenge: challenge,
        progress: (row['progress'] as num?)?.toInt() ?? 0,
        completed: row['completed'] as bool? ?? false,
      ));
    }
    return progress;
  }

  @override
  Future<void> upsertChallengeProgress(
    models.ChallengeProgress progress,
    DateTime periodStart,
  ) async {
    await _client.from('user_challenge_progress').upsert(
      {
        'user_id': _userId,
        'challenge_key': progress.challenge.key,
        'period_start': _dateString(periodStart),
        'progress': progress.progress,
        'completed': progress.completed,
        'completed_at': progress.completed
            ? DateTime.now().toUtc().toIso8601String()
            : null,
      },
      onConflict: 'user_id,challenge_key,period_start',
    );
  }

  String _dateString(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
