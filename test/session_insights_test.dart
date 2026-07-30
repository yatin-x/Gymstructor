import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/services/session_insights.dart';

WorkoutSession makeSession({
  int reps = 10,
  int goodReps = 9,
  double formScore = 88,
  double depthVariance = 4, // std ~2
  double avgTempo = 2.0,
  double avgSymmetry = 4,
}) {
  return WorkoutSession(
    exercise: ExerciseType.squat,
    reps: reps,
    goodReps: goodReps,
    formScore: formScore,
    avgPrimaryAngle: 95,
    depthVariance: depthVariance,
    avgTempoSeconds: avgTempo,
    avgSymmetry: avgSymmetry,
    durationSeconds: 40,
    startedAt: DateTime.now().subtract(const Duration(minutes: 2)),
    endedAt: DateTime.now(),
  );
}

void main() {
  group('SessionInsights.forSession', () {
    test('strong set gets strong ratings on depth and symmetry', () {
      final report = SessionInsights.forSession(makeSession());
      expect(report.metrics, isNotEmpty);
      expect(report.headline, isNotEmpty);

      final depth =
          report.metrics.firstWhere((m) => m.title == 'Depth consistency');
      expect(depth.rating, InsightRating.strong);

      final symmetry =
          report.metrics.firstWhere((m) => m.title == 'Left/right symmetry');
      expect(symmetry.rating, InsightRating.strong);

      final good = report.metrics.firstWhere((m) => m.title == 'Good reps');
      expect(good.rating, InsightRating.strong);
    });

    test('high symmetry gap is needsWork with even-sides tip', () {
      final report = SessionInsights.forSession(
        makeSession(avgSymmetry: 22, formScore: 55),
      );
      final symmetry =
          report.metrics.firstWhere((m) => m.title == 'Left/right symmetry');
      expect(symmetry.rating, InsightRating.needsWork);
      expect(symmetry.tip.toLowerCase(), contains('even'));
      expect(report.headline.toLowerCase(), contains('symmetry'));
    });
  });

  group('SessionInsights.forSessions', () {
    test('aggregate returns metrics for a non-empty list', () {
      final report = SessionInsights.forSessions([
        makeSession(),
        makeSession(reps: 8, goodReps: 7, formScore: 80, avgTempo: 2.4),
      ]);
      expect(report.metrics.length, greaterThanOrEqualTo(3));
      expect(report.overallFormScore, greaterThan(0));
      expect(report.avgPrimaryAngle, isNotNull);
      expect(report.headline, isNotEmpty);
    });

    test('empty list returns empty metrics', () {
      final report = SessionInsights.forSessions(const []);
      expect(report.metrics, isEmpty);
      expect(report.overallFormScore, 0);
    });
  });
}
