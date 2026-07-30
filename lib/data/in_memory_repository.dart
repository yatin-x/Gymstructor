import '../logic/exercise_type.dart';
import 'models.dart';
import 'repository.dart';

/// The canonical starter badge catalog. Keep in sync with the `badges` seed in
/// `supabase/migrations/0001_init.sql`.
const List<Badge> kBadgeCatalog = [
  Badge(
    key: 'first_set',
    title: 'First Set',
    description: 'Complete your first set',
    icon: 'play_arrow',
    xpReward: 25,
  ),
  Badge(
    key: 'reps_100',
    title: 'Century',
    description: 'Reach 100 total reps',
    icon: 'looks_one',
    xpReward: 25,
  ),
  Badge(
    key: 'reps_500',
    title: 'Five Hundred',
    description: 'Reach 500 total reps',
    icon: 'military_tech',
    xpReward: 50,
  ),
  Badge(
    key: 'streak_7',
    title: 'On Fire',
    description: 'Keep a 7-day streak',
    icon: 'local_fire_department',
    xpReward: 75,
  ),
  Badge(
    key: 'perfect_form',
    title: 'Perfect Form',
    description: 'Finish a set of 8+ reps with 100% good form',
    icon: 'verified',
    xpReward: 50,
  ),
  Badge(
    key: 'three_exercises',
    title: 'Well Rounded',
    description: 'Train all three exercises',
    icon: 'fitness_center',
    xpReward: 40,
  ),
  Badge(
    key: 'first_goal',
    title: 'Goal Getter',
    description: 'Complete your first goal',
    icon: 'flag',
    xpReward: 50,
  ),
  Badge(
    key: 'level_5',
    title: 'Level 5',
    description: 'Reach level 5',
    icon: 'star',
    xpReward: 50,
  ),
];

/// The canonical challenge catalog. Keep in sync with the `challenges` seed in
/// `supabase/migrations/0001_init.sql`.
const List<Challenge> kChallengeCatalog = [
  Challenge(
    key: 'daily_reps_30',
    title: 'Daily Grind',
    description: 'Do 30 reps today',
    cadence: 'daily',
    metric: 'reps',
    target: 30,
    xpReward: 30,
  ),
  Challenge(
    key: 'daily_sets_3',
    title: 'Triple Set',
    description: 'Complete 3 sets today',
    cadence: 'daily',
    metric: 'sets',
    target: 3,
    xpReward: 30,
  ),
  Challenge(
    key: 'daily_good_reps_15',
    title: 'Clean Reps',
    description: 'Do 15 good-form reps today',
    cadence: 'daily',
    metric: 'good_reps',
    target: 15,
    xpReward: 30,
  ),
  Challenge(
    key: 'weekly_reps_200',
    title: 'Weekly Volume',
    description: 'Do 200 reps this week',
    cadence: 'weekly',
    metric: 'reps',
    target: 200,
    xpReward: 100,
  ),
  Challenge(
    key: 'weekly_sets_10',
    title: 'Weekly Routine',
    description: 'Complete 10 sets this week',
    cadence: 'weekly',
    metric: 'sets',
    target: 10,
    xpReward: 100,
  ),
  Challenge(
    key: 'weekly_all_exercises',
    title: 'Full Spectrum',
    description: 'Train all 3 exercises this week',
    cadence: 'weekly',
    metric: 'exercises',
    target: 3,
    xpReward: 100,
  ),
];

/// In-memory [DataRepository] backed by lists and maps.
///
/// Used for unit tests and as the offline fallback so the app is fully
/// functional before Supabase is wired in. All data is lost on restart.
class InMemoryRepository implements DataRepository {
  Profile? _profile;
  int _sessionId = 0;
  int _goalId = 0;
  final List<WorkoutSession> _sessions = [];
  final List<Goal> _goals = [];
  final Set<String> _earnedBadges = {};

  /// key: `$challengeKey@${periodStart.toIso8601String()}`
  final Map<String, ChallengeProgress> _challengeProgress = {};

  @override
  Future<Profile?> getProfile() async => _profile;

  @override
  Future<void> upsertProfile(Profile profile) async {
    _profile = profile;
  }

  @override
  Future<int> insertSession(WorkoutSession session) async {
    final id = ++_sessionId;
    _sessions.add(session.copyWith(id: id));
    return id;
  }

  @override
  Future<void> deleteSession(int id) async {
    _sessions.removeWhere((s) => s.id == id);
  }

  @override
  Future<List<WorkoutSession>> recentSessions({int limit = 20}) async {
    final sorted = [..._sessions]
      ..sort((a, b) => b.endedAt.compareTo(a.endedAt));
    return sorted.take(limit).toList();
  }

  @override
  Future<Map<ExerciseType, int>> bestRepsByExercise() async {
    final best = <ExerciseType, int>{};
    for (final s in _sessions) {
      final current = best[s.exercise] ?? 0;
      if (s.reps > current) best[s.exercise] = s.reps;
    }
    return best;
  }

  @override
  Future<int> totalReps() async =>
      _sessions.fold<int>(0, (sum, s) => sum + s.reps);

  @override
  Future<int> totalSets() async => _sessions.length;

  @override
  Future<Set<ExerciseType>> exercisesAttempted() async =>
      _sessions.map((s) => s.exercise).toSet();

  @override
  Future<List<Goal>> getGoals() async => List.unmodifiable(_goals);

  @override
  Future<int> insertGoal(Goal goal) async {
    final id = ++_goalId;
    _goals.add(goal.copyWith(id: id));
    return id;
  }

  @override
  Future<void> updateGoal(Goal goal) async {
    final index = _goals.indexWhere((g) => g.id == goal.id);
    if (index >= 0) _goals[index] = goal;
  }

  @override
  Future<void> deleteGoal(int id) async {
    _goals.removeWhere((g) => g.id == id);
  }

  @override
  Future<List<Badge>> getBadgeCatalog() async => kBadgeCatalog;

  @override
  Future<Set<String>> getEarnedBadgeKeys() async => Set.of(_earnedBadges);

  @override
  Future<void> awardBadge(String key) async {
    _earnedBadges.add(key);
  }

  @override
  Future<List<Challenge>> getChallengeCatalog() async => kChallengeCatalog;

  @override
  Future<List<ChallengeProgress>> getChallengeProgress({
    required DateTime dailyPeriodStart,
    required DateTime weeklyPeriodStart,
  }) async {
    final daily = _stamp(dailyPeriodStart);
    final weekly = _stamp(weeklyPeriodStart);
    return _challengeProgress.entries
        .where((e) => e.key.endsWith(daily) || e.key.endsWith(weekly))
        .map((e) => e.value)
        .toList();
  }

  @override
  Future<void> upsertChallengeProgress(
    ChallengeProgress progress,
    DateTime periodStart,
  ) async {
    _challengeProgress[_key(progress.challenge.key, periodStart)] = progress;
  }

  String _stamp(DateTime d) => d.toIso8601String();

  String _key(String challengeKey, DateTime periodStart) =>
      '$challengeKey@${_stamp(periodStart)}';
}
