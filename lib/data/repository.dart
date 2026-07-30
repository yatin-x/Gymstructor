import '../logic/exercise_type.dart';
import 'models.dart';

/// The persistence seam for the app.
///
/// Every service talks to this interface only, so the app can run against an
/// [InMemoryRepository] (offline / unit tests) or a [SupabaseRepository]
/// (live backend) with no other code changes. Implementations must scope all
/// reads and writes to the currently signed-in user.
abstract class DataRepository {
  // Profile (XP / level / streak).
  Future<Profile?> getProfile();
  Future<void> upsertProfile(Profile profile);

  // Sessions (completed sets).
  Future<int> insertSession(WorkoutSession session);
  Future<void> deleteSession(int id);
  Future<List<WorkoutSession>> recentSessions({int limit = 20});
  Future<Map<ExerciseType, int>> bestRepsByExercise();
  Future<int> totalReps();
  Future<int> totalSets();
  Future<Set<ExerciseType>> exercisesAttempted();

  // Goals.
  Future<List<Goal>> getGoals();
  Future<int> insertGoal(Goal goal);
  Future<void> updateGoal(Goal goal);
  Future<void> deleteGoal(int id);

  // Badges.
  Future<List<Badge>> getBadgeCatalog();
  Future<Set<String>> getEarnedBadgeKeys();
  Future<void> awardBadge(String key);

  // Challenges.
  Future<List<Challenge>> getChallengeCatalog();

  /// Returns progress rows for the given period windows. Implementations only
  /// return rows that already exist; callers create missing ones via
  /// [upsertChallengeProgress].
  Future<List<ChallengeProgress>> getChallengeProgress({
    required DateTime dailyPeriodStart,
    required DateTime weeklyPeriodStart,
  });
  Future<void> upsertChallengeProgress(
    ChallengeProgress progress,
    DateTime periodStart,
  );
}
