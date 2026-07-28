import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/services/points_engine.dart';

void main() {
  group('xpForSet', () {
    test('returns 0 for no reps', () {
      expect(PointsEngine.xpForSet(reps: 0, goodReps: 0), 0);
    });

    test('base + per-rep for a short set', () {
      // 20 base + 8*2 = 36 (no form bonus: below min reps for bonus ratio)
      expect(PointsEngine.xpForSet(reps: 8, goodReps: 0), 36);
    });

    test('good-form bonus requires >=80% good and >=5 reps', () {
      // 12 reps, 11 good (>=80%): 20 + 24 + 15 = 59
      expect(PointsEngine.xpForSet(reps: 12, goodReps: 11), 59);
    });

    test('good-form bonus excluded below 80%', () {
      // 12 reps, 9 good (75%): 20 + 24 = 44
      expect(PointsEngine.xpForSet(reps: 12, goodReps: 9), 44);
    });

    test('good-form bonus excluded for tiny sets', () {
      // 4 reps all good: below min reps. 20 + 8 = 28
      expect(PointsEngine.xpForSet(reps: 4, goodReps: 4), 28);
    });

    test('per-rep XP is capped', () {
      // 40 reps: per-rep capped at +40. all good -> +15. total 20+40+15 = 75
      expect(PointsEngine.xpForSet(reps: 40, goodReps: 40), 75);
    });
  });

  group('level curve', () {
    test('xpForLevel boundaries', () {
      expect(PointsEngine.xpForLevel(1), 0);
      expect(PointsEngine.xpForLevel(2), 100);
      expect(PointsEngine.xpForLevel(3), 300);
      expect(PointsEngine.xpForLevel(5), 1000);
      expect(PointsEngine.xpForLevel(10), 4500);
    });

    test('levelForXp inverts thresholds', () {
      expect(PointsEngine.levelForXp(0), 1);
      expect(PointsEngine.levelForXp(99), 1);
      expect(PointsEngine.levelForXp(100), 2);
      expect(PointsEngine.levelForXp(299), 2);
      expect(PointsEngine.levelForXp(300), 3);
      expect(PointsEngine.levelForXp(1000), 5);
    });

    test('xpIntoLevel and xpToNextLevel', () {
      expect(PointsEngine.xpIntoLevel(150), 50); // level 2, 50 into it
      expect(PointsEngine.xpToNextLevel(150), 150); // 300-150
      expect(PointsEngine.xpSpanOfLevel(150), 200); // 300-100
    });
  });
}
