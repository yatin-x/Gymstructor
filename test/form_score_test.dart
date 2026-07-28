import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/services/form_score.dart';

RepSnapshot rep(
  double angle,
  double symmetry,
  bool good,
  DateTime t,
) =>
    RepSnapshot(
        primaryAngle: angle, symmetry: symmetry, isGood: good, timestamp: t);

void main() {
  group('FormScore.compute', () {
    test('empty list returns zeros', () {
      final a = FormScore.compute(const []);
      expect(a.reps, 0);
      expect(a.goodReps, 0);
      expect(a.score, 0);
      expect(a.avgPrimaryAngle, 0);
    });

    test('all-good, perfectly consistent set scores near 100', () {
      final t = DateTime(2026, 7, 28, 12, 0, 0);
      final snaps = [
        for (var i = 0; i < 6; i++)
          rep(95.0, 3.0, true, t.add(Duration(seconds: i * 2))),
      ];
      final a = FormScore.compute(snaps);
      expect(a.reps, 6);
      expect(a.goodReps, 6);
      expect(a.score, greaterThan(95));
      expect(a.avgPrimaryAngle, closeTo(95.0, 0.001));
      expect(a.depthVariance, closeTo(0, 0.0001));
      expect(a.avgTempoSeconds, closeTo(2.0, 0.001));
      expect(a.avgSymmetry, closeTo(3.0, 0.001));
    });

    test('half-good reps lower the score', () {
      final t = DateTime(2026, 7, 28, 12, 0, 0);
      final snaps = [
        for (var i = 0; i < 6; i++)
          rep(95.0, 3.0, i.isEven, t.add(Duration(seconds: i * 2))),
      ];
      final good = FormScore.compute([
        for (var i = 0; i < 6; i++)
          rep(95.0, 3.0, true, t.add(Duration(seconds: i * 2))),
      ]);
      final mixed = FormScore.compute(snaps);
      expect(mixed.goodReps, 3);
      expect(mixed.score, lessThan(good.score));
    });

    test('inconsistent depth lowers the score', () {
      final t = DateTime(2026, 7, 28, 12, 0, 0);
      final steady = FormScore.compute([
        for (var i = 0; i < 5; i++)
          rep(95.0, 3.0, true, t.add(Duration(seconds: i * 2))),
      ]);
      final ragged = FormScore.compute([
        rep(80.0, 3.0, true, t),
        rep(110.0, 3.0, true, t.add(const Duration(seconds: 2))),
        rep(85.0, 3.0, true, t.add(const Duration(seconds: 4))),
        rep(115.0, 3.0, true, t.add(const Duration(seconds: 6))),
        rep(90.0, 3.0, true, t.add(const Duration(seconds: 8))),
      ]);
      expect(ragged.depthVariance, greaterThan(steady.depthVariance));
      expect(ragged.score, lessThan(steady.score));
    });

    test('single rep has neutral tempo and no depth variance', () {
      final a = FormScore.compute([rep(95.0, 4.0, true, DateTime(2026, 7, 28))]);
      expect(a.reps, 1);
      expect(a.depthVariance, 0);
      expect(a.avgTempoSeconds, 0);
      // Single good rep with tight symmetry should still score high.
      expect(a.score, greaterThan(80));
    });

    test('score is clamped to 0..100', () {
      final t = DateTime(2026, 7, 28);
      final a = FormScore.compute([
        for (var i = 0; i < 4; i++)
          rep(40.0 + i * 40, 40.0, false, t.add(Duration(seconds: i))),
      ]);
      expect(a.score, inInclusiveRange(0, 100));
    });
  });
}
