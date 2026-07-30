import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'badge_engine.dart';
import 'points_engine.dart';
import 'streak_logic.dart';

/// What a completed set earned, returned to the UI for the celebration sheet.
class AwardBundle {
  const AwardBundle({
    required this.xpGained,
    required this.totalXp,
    required this.level,
    this.leveledUp = false,
    required this.streakNow,
    required this.longestStreak,
    this.newBadges = const [],
    this.completedChallenges = const [],
    this.goalsCompleted = 0,
  });

  final int xpGained;
  final int totalXp;
  final int level;
  final bool leveledUp;
  final int streakNow;
  final int longestStreak;
  final List<Badge> newBadges;
  final List<Challenge> completedChallenges;
  final int goalsCompleted;
}

/// Orchestrates the gamification loop: XP/levels, daily streaks, badges, and
/// daily/weekly challenges. Pure logic lives in the engine classes; this
/// service coordinates repository reads/writes and holds the live state the
/// UI watches.
class GamificationService extends ChangeNotifier {
  GamificationService(this._repo);

  final DataRepository _repo;

  Profile? profile;
  List<Badge> badges = [];
  Set<String> earnedBadgeKeys = {};
  List<ChallengeProgress> challenges = [];
  bool loading = false;
  String? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      badges = await _repo.getBadgeCatalog();
      earnedBadgeKeys = await _repo.getEarnedBadgeKeys();
      profile = await _repo.getProfile();
      await _loadChallenges();
    } catch (e) {
      debugPrint('GamificationService.load failed: $e');
      error = 'Could not load progress';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadChallenges() async {
    final catalog = await _repo.getChallengeCatalog();
    final now = DateTime.now();
    final daily = _dayStart(now);
    final weekly = _weekStart(now);
    final existing = await _repo.getChallengeProgress(
      dailyPeriodStart: daily,
      weeklyPeriodStart: weekly,
    );
    final byKey = {for (final p in existing) p.challenge.key: p};
    challenges = [
      for (final c in catalog)
        byKey[c.key] ?? ChallengeProgress(challenge: c),
    ];
  }

  /// Runs the full award pipeline for a completed set and persists the result.
  ///
  /// [aggregateStats] supplies cheap totals (totalReps, totalSets,
  /// exercisesAttempted) so the service needn't load all sessions, and
  /// [goalsCompleted] is the count from `GoalsService.applySetProgress` for
  /// this set.
  Future<AwardBundle> onSetCompleted(
    WorkoutSession saved, {
    required int totalReps,
    required int totalSets,
    required Set<dynamic> exercisesAttempted,
    required int goalsCompleted,
  }) async {
    final now = DateTime.now();
    var xpGained = 0;

    // --- XP for the set itself ---
    xpGained += PointsEngine.xpForSet(reps: saved.reps, goodReps: saved.goodReps);

    // --- Streak (bonus on the first set of the day) ---
    final previous = profile ?? const Profile(id: '');
    final streak = StreakLogic.advance(
      lastActiveDate: previous.lastActiveDate,
      currentStreak: previous.currentStreak,
      longestStreak: previous.longestStreak,
      today: now,
    );
    if (streak.streakAdvanced) {
      xpGained += PointsEngine.dailyStreakXp;
    }

    // --- Challenges ---
    final completedChallenges = await _advanceChallenges(saved, now);
    for (final c in completedChallenges) {
      xpGained += c.xpReward;
    }

    // --- Goal completion XP ---
    xpGained += goalsCompleted * PointsEngine.goalCompletedXp;

    // --- Level ---
    final newTotalXp = previous.xp + xpGained;
    final newLevel = PointsEngine.levelForXp(newTotalXp);
    final leveledUp = newLevel > previous.level;

    // --- Badges (evaluated with post-award stats) ---
    final stats = BadgeStats(
      totalReps: totalReps,
      totalSets: totalSets,
      exercisesAttempted: exercisesAttempted.cast(),
      currentStreak: streak.currentStreak,
      level: newLevel,
      goalsCompleted: goalsCompleted,
    );
    final newBadgeKeys = BadgeEngine.evaluate(
      alreadyEarned: earnedBadgeKeys,
      stats: stats,
      justSaved: saved,
    );
    final newBadges = <Badge>[];
    for (final key in newBadgeKeys) {
      final badge = badges.firstWhere(
        (b) => b.key == key,
        orElse: () => Badge(
            key: key, title: key, description: '', icon: 'emoji_events'),
      );
      xpGained += badge.xpReward;
      newBadges.add(badge);
    }

    // Recompute XP/level now that badge XP is included.
    final finalTotalXp = previous.xp + xpGained;
    final finalLevel = PointsEngine.levelForXp(finalTotalXp);

    // --- Persist ---
    final updatedProfile = previous.copyWith(
      xp: finalTotalXp,
      level: finalLevel,
      currentStreak: streak.currentStreak,
      longestStreak: streak.longestStreak,
      lastActiveDate: streak.lastActiveDate,
    );
    profile = updatedProfile;
    earnedBadgeKeys = {...earnedBadgeKeys, ...newBadgeKeys};
    try {
      await _repo.upsertProfile(updatedProfile);
      for (final key in newBadgeKeys) {
        await _repo.awardBadge(key);
      }
    } catch (e) {
      debugPrint('GamificationService.onSetCompleted persist failed: $e');
      error = 'Could not save progress';
    }
    notifyListeners();

    return AwardBundle(
      xpGained: xpGained,
      totalXp: finalTotalXp,
      level: finalLevel,
      leveledUp: leveledUp || finalLevel > previous.level,
      streakNow: streak.currentStreak,
      longestStreak: streak.longestStreak,
      newBadges: newBadges,
      completedChallenges: completedChallenges,
      goalsCompleted: goalsCompleted,
    );
  }

  /// Advances challenge progress for the current day/week from a saved set and
  /// returns the challenges newly completed by it.
  Future<List<Challenge>> _advanceChallenges(
    WorkoutSession saved,
    DateTime now,
  ) async {
    final daily = _dayStart(now);
    final weekly = _weekStart(now);
    final completed = <Challenge>[];
    final updated = <ChallengeProgress>[];

    for (final cp in challenges) {
      final periodStart = cp.challenge.isDaily ? daily : weekly;
      if (cp.completed) {
        updated.add(cp);
        continue;
      }
      final contribution = _contribution(cp.challenge.metric, saved);
      if (contribution <= 0) {
        updated.add(cp);
        continue;
      }
      final newProgress = cp.progress + contribution;
      final nowCompleted = newProgress >= cp.challenge.target;
      final next = cp.copyWith(
        progress: newProgress,
        completed: nowCompleted,
      );
      try {
        await _repo.upsertChallengeProgress(next, periodStart);
      } catch (_) {
        // Keep local progress on failure.
      }
      if (nowCompleted) completed.add(cp.challenge);
      updated.add(next);
    }
    challenges = updated;
    return completed;
  }

  int _contribution(String metric, WorkoutSession saved) {
    switch (metric) {
      case 'reps':
        return saved.reps;
      case 'sets':
        return 1;
      case 'good_reps':
        return saved.goodReps;
      case 'exercises':
        // Distinct-exercise challenges are handled via accumulated progress;
        // a single set contributes 1 toward its own exercise.
        return 1;
      default:
        return 0;
    }
  }

  static DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  /// ISO-8601 week start (Monday).
  static DateTime _weekStart(DateTime d) {
    final day = _dayStart(d);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }
}
