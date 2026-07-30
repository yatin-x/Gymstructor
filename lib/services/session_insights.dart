import 'dart:math' as math;

import '../data/models.dart';
import 'form_score.dart';

enum InsightRating { strong, ok, needsWork }

class SessionMetricInsight {
  const SessionMetricInsight({
    required this.title,
    required this.score,
    required this.rating,
    required this.summary,
    required this.tip,
  });

  final String title;

  /// 0–1 quality score for this metric.
  final double score;
  final InsightRating rating;
  final String summary;
  final String tip;

  String get ratingLabel {
    switch (rating) {
      case InsightRating.strong:
        return 'Strong';
      case InsightRating.ok:
        return 'OK';
      case InsightRating.needsWork:
        return 'Needs work';
    }
  }
}

class SessionInsightReport {
  const SessionInsightReport({
    required this.overallFormScore,
    required this.headline,
    required this.metrics,
    this.avgPrimaryAngle,
    this.avgTempoSeconds,
    this.avgSymmetry,
  });

  /// 0–100 average form score across the session(s).
  final double overallFormScore;
  final String headline;
  final List<SessionMetricInsight> metrics;
  final double? avgPrimaryAngle;
  final double? avgTempoSeconds;
  final double? avgSymmetry;
}

/// Plain-language form insights from saved set aggregates, using the same
/// thresholds as [FormScore].
class SessionInsights {
  SessionInsights._();

  static const double _strongFloor = 0.75;
  static const double _okFloor = 0.45;

  static SessionInsightReport forSession(WorkoutSession session) {
    final goodRatio =
        session.reps <= 0 ? 0.0 : (session.goodReps / session.reps).clamp(0.0, 1.0);
    final depthStd = session.depthVariance == null
        ? null
        : math.sqrt(math.max(0, session.depthVariance!));
    final depthScore = depthStd == null
        ? null
        : (1 - (depthStd / FormScore.maxDepthStdDeg)).clamp(0.0, 1.0);
    final symmetryScore = session.avgSymmetry == null
        ? null
        : (1 - (session.avgSymmetry! / FormScore.maxSymmetryDeg))
            .clamp(0.0, 1.0);

    // Per-set we only store avg tempo, not tempo std — treat as available
    // context with a neutral consistency score when present.
    final tempoScore = session.avgTempoSeconds == null ? null : 0.7;

    final metrics = <SessionMetricInsight>[
      _goodRepsInsight(goodRatio, session.goodReps, session.reps),
      if (depthScore != null)
        _depthInsight(depthScore, depthStd!)
      else
        const SessionMetricInsight(
          title: 'Depth consistency',
          score: 0,
          rating: InsightRating.ok,
          summary: 'Depth data was not captured for this set.',
          tip: 'Keep the full body in frame so depth can be measured.',
        ),
      if (tempoScore != null)
        _tempoInsightSingleSet(tempoScore, session.avgTempoSeconds!)
      else
        const SessionMetricInsight(
          title: 'Tempo',
          score: 0,
          rating: InsightRating.ok,
          summary: 'Tempo was not captured for this set.',
          tip: 'Move at a steady pace so tempo can be tracked.',
        ),
      if (symmetryScore != null)
        _symmetryInsight(symmetryScore, session.avgSymmetry!)
      else
        const SessionMetricInsight(
          title: 'Left/right symmetry',
          score: 0,
          rating: InsightRating.ok,
          summary: 'Symmetry data was not captured for this set.',
          tip: 'Face the camera squarely so both sides are visible.',
        ),
    ];

    return SessionInsightReport(
      overallFormScore: session.formScore,
      headline: _headline(session.formScore, metrics),
      metrics: metrics,
      avgPrimaryAngle: session.avgPrimaryAngle,
      avgTempoSeconds: session.avgTempoSeconds,
      avgSymmetry: session.avgSymmetry,
    );
  }

  static SessionInsightReport forSessions(List<WorkoutSession> sessions) {
    if (sessions.isEmpty) {
      return const SessionInsightReport(
        overallFormScore: 0,
        headline: 'Complete a set to unlock insights.',
        metrics: [],
      );
    }

    final overall = sessions
            .map((s) => s.formScore)
            .reduce((a, b) => a + b) /
        sessions.length;

    final depthValues = [
      for (final s in sessions)
        if (s.depthVariance != null) math.sqrt(math.max(0, s.depthVariance!)),
    ];
    final avgDepthStd = depthValues.isEmpty
        ? null
        : depthValues.reduce((a, b) => a + b) / depthValues.length;
    final depthScore = avgDepthStd == null
        ? null
        : (1 - (avgDepthStd / FormScore.maxDepthStdDeg)).clamp(0.0, 1.0);

    final tempoValues = [
      for (final s in sessions)
        if (s.avgTempoSeconds != null) s.avgTempoSeconds!,
    ];
    final avgTempo = tempoValues.isEmpty
        ? null
        : tempoValues.reduce((a, b) => a + b) / tempoValues.length;
    double? tempoScore;
    if (tempoValues.length >= 2) {
      final mean = avgTempo!;
      final variance = tempoValues
              .map((t) => (t - mean) * (t - mean))
              .reduce((a, b) => a + b) /
          tempoValues.length;
      final std = math.sqrt(variance);
      tempoScore = (1 - (std / FormScore.maxTempoStdSec)).clamp(0.0, 1.0);
    } else if (tempoValues.length == 1) {
      tempoScore = 0.7;
    }

    final symValues = [
      for (final s in sessions)
        if (s.avgSymmetry != null) s.avgSymmetry!,
    ];
    final avgSym = symValues.isEmpty
        ? null
        : symValues.reduce((a, b) => a + b) / symValues.length;
    final symmetryScore = avgSym == null
        ? null
        : (1 - (avgSym / FormScore.maxSymmetryDeg)).clamp(0.0, 1.0);

    final totalReps = sessions.fold<int>(0, (sum, s) => sum + s.reps);
    final totalGood = sessions.fold<int>(0, (sum, s) => sum + s.goodReps);
    final goodRatio =
        totalReps <= 0 ? 0.0 : (totalGood / totalReps).clamp(0.0, 1.0);

    final avgDepthAngle = () {
      final values = [
        for (final s in sessions)
          if (s.avgPrimaryAngle != null) s.avgPrimaryAngle!,
      ];
      return values.isEmpty
          ? null
          : values.reduce((a, b) => a + b) / values.length;
    }();

    final metrics = <SessionMetricInsight>[
      _goodRepsInsight(goodRatio, totalGood, totalReps),
      if (depthScore != null)
        _depthInsight(depthScore, avgDepthStd!)
      else
        const SessionMetricInsight(
          title: 'Depth consistency',
          score: 0,
          rating: InsightRating.ok,
          summary: 'Not enough depth data across recent sets.',
          tip: 'Finish a few more sets with the full body in frame.',
        ),
      if (tempoScore != null)
        tempoValues.length >= 2
            ? _tempoInsightAggregate(tempoScore, avgTempo!)
            : _tempoInsightSingleSet(tempoScore, avgTempo!)
      else
        const SessionMetricInsight(
          title: 'Tempo consistency',
          score: 0,
          rating: InsightRating.ok,
          summary: 'Not enough tempo data across recent sets.',
          tip: 'Complete more sets at a steady pace.',
        ),
      if (symmetryScore != null)
        _symmetryInsight(symmetryScore, avgSym!)
      else
        const SessionMetricInsight(
          title: 'Left/right symmetry',
          score: 0,
          rating: InsightRating.ok,
          summary: 'Not enough symmetry data across recent sets.',
          tip: 'Face the camera squarely on your next sets.',
        ),
    ];

    return SessionInsightReport(
      overallFormScore: overall,
      headline: _headline(overall, metrics, plural: true),
      metrics: metrics,
      avgPrimaryAngle: avgDepthAngle,
      avgTempoSeconds: avgTempo,
      avgSymmetry: avgSym,
    );
  }

  static InsightRating _ratingFor(double score) {
    if (score >= _strongFloor) return InsightRating.strong;
    if (score >= _okFloor) return InsightRating.ok;
    return InsightRating.needsWork;
  }

  static SessionMetricInsight _goodRepsInsight(
    double goodRatio,
    int goodReps,
    int reps,
  ) {
    final rating = _ratingFor(goodRatio);
    final pct = (goodRatio * 100).round();
    switch (rating) {
      case InsightRating.strong:
        return SessionMetricInsight(
          title: 'Good reps',
          score: goodRatio,
          rating: rating,
          summary: '$goodReps of $reps reps looked solid ($pct%).',
          tip: 'Keep the same control — you are locking in quality.',
        );
      case InsightRating.ok:
        return SessionMetricInsight(
          title: 'Good reps',
          score: goodRatio,
          rating: rating,
          summary: '$goodReps of $reps reps passed form checks ($pct%).',
          tip: 'Slow the bottom of each rep and brace before you push.',
        );
      case InsightRating.needsWork:
        return SessionMetricInsight(
          title: 'Good reps',
          score: goodRatio,
          rating: rating,
          summary: 'Only $goodReps of $reps reps passed form checks ($pct%).',
          tip: 'Prioritize clean form over speed — fewer perfect reps beat sloppy volume.',
        );
    }
  }

  static SessionMetricInsight _depthInsight(double score, double depthStd) {
    final rating = _ratingFor(score);
    switch (rating) {
      case InsightRating.strong:
        return SessionMetricInsight(
          title: 'Depth consistency',
          score: score,
          rating: rating,
          summary:
              'Your depth stayed steady (spread ~${depthStd.toStringAsFixed(1)}°).',
          tip: 'Nice control — hit that same depth each rep.',
        );
      case InsightRating.ok:
        return SessionMetricInsight(
          title: 'Depth consistency',
          score: score,
          rating: rating,
          summary:
              'Depth varied a bit across reps (spread ~${depthStd.toStringAsFixed(1)}°).',
          tip: 'Pick a target depth and pause briefly at the bottom.',
        );
      case InsightRating.needsWork:
        return SessionMetricInsight(
          title: 'Depth consistency',
          score: score,
          rating: rating,
          summary:
              'Depth swung a lot between reps (spread ~${depthStd.toStringAsFixed(1)}°).',
          tip: 'Go deeper and match the same bottom on every rep.',
        );
    }
  }

  static SessionMetricInsight _tempoInsightSingleSet(
    double score,
    double avgTempo,
  ) {
    final rating = _ratingFor(score);
    return SessionMetricInsight(
      title: 'Tempo',
      score: score,
      rating: rating,
      summary:
          'Average pace was about ${avgTempo.toStringAsFixed(1)}s per rep.',
      tip: rating == InsightRating.needsWork
          ? 'Keep a steady rhythm — no rush on the way up.'
          : 'Hold a steady cadence; compare sets to see if you rush.',
    );
  }

  static SessionMetricInsight _tempoInsightAggregate(
    double score,
    double avgTempo,
  ) {
    final rating = _ratingFor(score);
    switch (rating) {
      case InsightRating.strong:
        return SessionMetricInsight(
          title: 'Tempo consistency',
          score: score,
          rating: rating,
          summary:
              'Pace stayed even across sets (~${avgTempo.toStringAsFixed(1)}s/rep).',
          tip: 'Keep that rhythm — consistency builds strength.',
        );
      case InsightRating.ok:
        return SessionMetricInsight(
          title: 'Tempo consistency',
          score: score,
          rating: rating,
          summary:
              'Pace shifted between sets (~${avgTempo.toStringAsFixed(1)}s/rep avg).',
          tip: 'Count the same tempo down and up each rep.',
        );
      case InsightRating.needsWork:
        return SessionMetricInsight(
          title: 'Tempo consistency',
          score: score,
          rating: rating,
          summary:
              'Tempo was uneven across recent sets (~${avgTempo.toStringAsFixed(1)}s/rep avg).',
          tip: 'Slow the eccentric and avoid rushing the last reps.',
        );
    }
  }

  static SessionMetricInsight _symmetryInsight(double score, double avgSym) {
    final rating = _ratingFor(score);
    switch (rating) {
      case InsightRating.strong:
        return SessionMetricInsight(
          title: 'Left/right symmetry',
          score: score,
          rating: rating,
          summary:
              'Both sides moved evenly (~${avgSym.toStringAsFixed(1)}° difference).',
          tip: 'Great balance — keep the camera centered on you.',
        );
      case InsightRating.ok:
        return SessionMetricInsight(
          title: 'Left/right symmetry',
          score: score,
          rating: rating,
          summary:
              'Mild left/right imbalance (~${avgSym.toStringAsFixed(1)}°).',
          tip: 'Even out both sides — feel equal pressure left and right.',
        );
      case InsightRating.needsWork:
        return SessionMetricInsight(
          title: 'Left/right symmetry',
          score: score,
          rating: rating,
          summary:
              'One side is doing more work (~${avgSym.toStringAsFixed(1)}° gap).',
          tip: 'Even out both sides — slow down and match left to right.',
        );
    }
  }

  static String _headline(
    double formScore,
    List<SessionMetricInsight> metrics, {
    bool plural = false,
  }) {
    final weak = metrics
        .where((m) => m.rating == InsightRating.needsWork)
        .toList();
    final setWord = plural ? 'sets' : 'set';
    if (weak.isNotEmpty) {
      final focus = weak.first.title.toLowerCase();
      if (formScore >= 70) {
        return 'Solid $setWord — focus on $focus next.';
      }
      return 'Room to improve — start with $focus.';
    }
    if (formScore >= 85) {
      return plural
          ? 'Excellent form across recent sets.'
          : 'Excellent set — form looks locked in.';
    }
    if (formScore >= 70) {
      return plural
          ? 'Strong recent form — keep stacking clean sets.'
          : 'Solid set — keep stacking clean reps.';
    }
    return plural
        ? 'Form is building — prioritize quality over speed.'
        : 'Form is building — prioritize quality over speed.';
  }
}
