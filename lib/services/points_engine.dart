/// Pure, synchronous XP and level logic. No repository, no Flutter — fully
/// unit-testable.
///
/// The model is completion-focused: XP is earned for finishing sets, hitting
/// goals, keeping streaks, and completing challenges — never per raw rep —
/// so the system can't be farmed by flailing through sloppy reps.
class PointsEngine {
  PointsEngine._();

  /// Base XP for completing any set.
  static const int setBaseXp = 20;

  /// XP per rep in a completed set, capped so very long sets don't dominate.
  static const int perRepXp = 2;
  static const int perRepCap = 40; // = 20 reps

  /// Bonus for a set that is both long enough and mostly good form.
  static const int goodFormBonus = 15;
  static const int goodFormMinReps = 5;
  static const double goodFormRatio = 0.8;

  /// One-time / milestone awards.
  static const int goalCompletedXp = 50;
  static const int dailyStreakXp = 10;
  static const int dailyChallengeXp = 30;
  static const int weeklyChallengeXp = 100;

  /// XP earned for completing a single set, from rep count and form only.
  static int xpForSet({required int reps, required int goodReps}) {
    if (reps <= 0) return 0;
    var xp = setBaseXp;
    xp += (reps * perRepXp).clamp(0, perRepCap);
    if (reps >= goodFormMinReps && goodReps / reps >= goodFormRatio) {
      xp += goodFormBonus;
    }
    return xp;
  }

  /// Cumulative XP required to *reach* [level]. Quadratic curve:
  /// level n requires `50 * n * (n - 1)` total XP. L1=0, L2=100, L3=300,
  /// L5=1000, L10=4500.
  static int xpForLevel(int level) {
    if (level <= 1) return 0;
    return 50 * level * (level - 1);
  }

  /// The level a given total XP corresponds to (largest n with
  /// xpForLevel(n) <= xp).
  static int levelForXp(int xp) {
    if (xp < 0) return 1;
    var level = 1;
    while (xpForLevel(level + 1) <= xp) {
      level++;
    }
    return level;
  }

  /// XP accumulated within the current level (for the progress bar).
  static int xpIntoLevel(int xp) => xp - xpForLevel(levelForXp(xp));

  /// XP still needed to reach the next level.
  static int xpToNextLevel(int xp) {
    final level = levelForXp(xp);
    return xpForLevel(level + 1) - xp;
  }

  /// XP span of the current level (denominator for the progress bar).
  static int xpSpanOfLevel(int xp) {
    final level = levelForXp(xp);
    return xpForLevel(level + 1) - xpForLevel(level);
  }
}
