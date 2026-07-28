import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/services/streak_logic.dart';

void main() {
  group('StreakLogic.advance', () {
    test('first ever set starts streak at 1 and awards bonus', () {
      final r = StreakLogic.advance(
        lastActiveDate: null,
        currentStreak: 0,
        longestStreak: 0,
        today: DateTime(2026, 7, 28, 18, 30),
      );
      expect(r.currentStreak, 1);
      expect(r.longestStreak, 1);
      expect(r.streakAdvanced, isTrue);
      expect(r.lastActiveDate, DateTime(2026, 7, 28));
    });

    test('same-day set is a no-op with no bonus', () {
      final r = StreakLogic.advance(
        lastActiveDate: DateTime(2026, 7, 28, 7, 0),
        currentStreak: 3,
        longestStreak: 5,
        today: DateTime(2026, 7, 28, 19, 0),
      );
      expect(r.currentStreak, 3);
      expect(r.longestStreak, 5);
      expect(r.streakAdvanced, isFalse);
    });

    test('consecutive day increments streak', () {
      final r = StreakLogic.advance(
        lastActiveDate: DateTime(2026, 7, 27, 22, 0),
        currentStreak: 3,
        longestStreak: 5,
        today: DateTime(2026, 7, 28, 6, 0),
      );
      expect(r.currentStreak, 4);
      expect(r.longestStreak, 5);
      expect(r.streakAdvanced, isTrue);
    });

    test('gap of more than a day resets streak to 1', () {
      final r = StreakLogic.advance(
        lastActiveDate: DateTime(2026, 7, 25),
        currentStreak: 6,
        longestStreak: 6,
        today: DateTime(2026, 7, 28),
      );
      expect(r.currentStreak, 1);
      expect(r.longestStreak, 6); // longest preserved
      expect(r.streakAdvanced, isTrue);
    });

    test('longest streak updates when current exceeds it', () {
      final r = StreakLogic.advance(
        lastActiveDate: DateTime(2026, 7, 27),
        currentStreak: 5,
        longestStreak: 5,
        today: DateTime(2026, 7, 28),
      );
      expect(r.currentStreak, 6);
      expect(r.longestStreak, 6);
    });

    test('month boundary is consecutive', () {
      final r = StreakLogic.advance(
        lastActiveDate: DateTime(2026, 1, 31),
        currentStreak: 2,
        longestStreak: 2,
        today: DateTime(2026, 2, 1),
      );
      expect(r.currentStreak, 3);
      expect(r.streakAdvanced, isTrue);
    });

    test('year boundary is consecutive', () {
      final r = StreakLogic.advance(
        lastActiveDate: DateTime(2025, 12, 31),
        currentStreak: 9,
        longestStreak: 9,
        today: DateTime(2026, 1, 1),
      );
      expect(r.currentStreak, 10);
      expect(r.longestStreak, 10);
    });
  });
}
