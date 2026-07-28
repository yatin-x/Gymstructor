/// Result of advancing a streak for a completed set.
class StreakResult {
  const StreakResult({
    required this.currentStreak,
    required this.longestStreak,
    required this.lastActiveDate,
    required this.streakAdvanced,
  });

  final int currentStreak;
  final int longestStreak;
  final DateTime lastActiveDate;

  /// True when today's first set extended (or started) the streak — i.e. this
  /// set should award the daily-streak XP bonus.
  final bool streakAdvanced;
}

/// Pure, timezone-safe consecutive-day streak logic.
///
/// All comparisons use local calendar dates (year/month/day), never raw
/// timestamps, so time-of-day and DST can never double-count or skip a day.
class StreakLogic {
  StreakLogic._();

  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  /// Given the stored streak state and the date of the set being completed,
  /// returns the updated streak state.
  static StreakResult advance({
    required DateTime? lastActiveDate,
    required int currentStreak,
    required int longestStreak,
    required DateTime today,
  }) {
    final todayDate = dateOnly(today);

    if (lastActiveDate == null) {
      // First ever set.
      return StreakResult(
        currentStreak: 1,
        longestStreak: longestStreak < 1 ? 1 : longestStreak,
        lastActiveDate: todayDate,
        streakAdvanced: true,
      );
    }

    final last = dateOnly(lastActiveDate);
    final difference = todayDate.difference(last).inDays;

    if (difference == 0) {
      // Already trained today: streak unchanged, no new bonus.
      return StreakResult(
        currentStreak: currentStreak,
        longestStreak: longestStreak,
        lastActiveDate: todayDate,
        streakAdvanced: false,
      );
    }

    final newCurrent = difference == 1 ? currentStreak + 1 : 1;
    final newLongest = newCurrent > longestStreak ? newCurrent : longestStreak;
    return StreakResult(
      currentStreak: newCurrent,
      longestStreak: newLongest,
      lastActiveDate: todayDate,
      streakAdvanced: true,
    );
  }
}
