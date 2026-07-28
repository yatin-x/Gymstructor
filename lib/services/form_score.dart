import 'dart:math' as math;

import '../data/models.dart';

/// Aggregated metrics for one completed set, derived from per-rep snapshots.
class SetAggregates {
  const SetAggregates({
    required this.reps,
    required this.goodReps,
    required this.score,
    required this.avgPrimaryAngle,
    required this.depthVariance,
    required this.avgTempoSeconds,
    required this.avgSymmetry,
  });

  final int reps;
  final int goodReps;

  /// 0–100 form score for the set.
  final double score;

  /// Mean primary joint angle at the rep boundary, degrees.
  final double avgPrimaryAngle;

  /// Population variance of the per-rep primary angle, degrees². Lower means
  /// more consistent depth.
  final double depthVariance;

  /// Mean seconds per rep.
  final double avgTempoSeconds;

  /// Mean left/right symmetry value, degrees. Lower means more symmetric.
  final double avgSymmetry;
}

/// Pure per-set aggregation + form scoring from per-rep snapshots.
///
/// The score blends four signals: how many reps were judged good (50%), how
/// consistent the depth was (20%), how consistent the tempo was (15%), and how
/// symmetric the movement was (15%).
class FormScore {
  FormScore._();

  /// Symmetry value (degrees) at or above which the symmetry component is 0.
  static const double maxSymmetryDeg = 25.0;

  /// Standard deviation of the primary angle (degrees) at or above which the
  /// depth-consistency component is 0.
  static const double maxDepthStdDeg = 15.0;

  /// Standard deviation of per-rep tempo (seconds) at or above which the
  /// tempo-consistency component is 0.
  static const double maxTempoStdSec = 1.5;

  static SetAggregates compute(List<RepSnapshot> reps) {
    final count = reps.length;
    if (count == 0) {
      return const SetAggregates(
        reps: 0,
        goodReps: 0,
        score: 0,
        avgPrimaryAngle: 0,
        depthVariance: 0,
        avgTempoSeconds: 0,
        avgSymmetry: 0,
      );
    }

    final goodReps = reps.where((r) => r.isGood).length;
    final primaryAngles = reps.map((r) => r.primaryAngle).toList();
    final symmetries = reps.map((r) => r.symmetry).toList();

    final avgPrimary = _mean(primaryAngles);
    final depthVar = _variance(primaryAngles);
    final avgSym = _mean(symmetries);

    // Tempo from consecutive timestamps; a single-rep set gets a neutral tempo.
    final tempos = <double>[];
    for (var i = 1; i < count; i++) {
      final dt = reps[i].timestamp.difference(reps[i - 1].timestamp).inMilliseconds /
          1000.0;
      if (dt > 0) tempos.add(dt);
    }
    final avgTempo = tempos.isEmpty ? 0.0 : _mean(tempos);
    final tempoVar = tempos.isEmpty ? 0.0 : _variance(tempos);

    final score = _score(
      goodRatio: goodReps / count,
      depthStd: math.sqrt(depthVar),
      tempoStd: math.sqrt(tempoVar),
      avgSymmetry: avgSym,
      singleRep: count == 1,
    );

    return SetAggregates(
      reps: count,
      goodReps: goodReps,
      score: score,
      avgPrimaryAngle: avgPrimary,
      depthVariance: depthVar,
      avgTempoSeconds: avgTempo,
      avgSymmetry: avgSym,
    );
  }

  static double _score({
    required double goodRatio,
    required double depthStd,
    required double tempoStd,
    required double avgSymmetry,
    required bool singleRep,
  }) {
    final goodComponent = goodRatio * 50.0;
    final depthComponent = (1 - (depthStd / maxDepthStdDeg).clamp(0.0, 1.0)) * 20.0;
    // With one rep there is no tempo signal; treat it as perfectly consistent.
    final tempoComponent = singleRep
        ? 15.0
        : (1 - (tempoStd / maxTempoStdSec).clamp(0.0, 1.0)) * 15.0;
    final symmetryComponent =
        (1 - (avgSymmetry / maxSymmetryDeg).clamp(0.0, 1.0)) * 15.0;

    return (goodComponent + depthComponent + tempoComponent + symmetryComponent)
        .clamp(0.0, 100.0);
  }

  static double _mean(List<double> values) =>
      values.reduce((a, b) => a + b) / values.length;

  static double _variance(List<double> values) {
    if (values.length < 2) return 0.0;
    final mean = _mean(values);
    final sumSq =
        values.fold<double>(0, (sum, v) => sum + (v - mean) * (v - mean));
    return sumSq / values.length;
  }
}
