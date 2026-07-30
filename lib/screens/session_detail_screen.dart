import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../logic/exercise_type.dart';
import '../services/session_insights.dart';
import '../services/session_service.dart';

const _accentSquat = Color(0xFF18A058);
const _accentPushup = Color(0xFF4EA1FF);
const _accentDeadlift = Color(0xFFFFB020);

Color _accentFor(ExerciseType exercise) {
  switch (exercise) {
    case ExerciseType.squat:
      return _accentSquat;
    case ExerciseType.pushup:
      return _accentPushup;
    case ExerciseType.deadlift:
      return _accentDeadlift;
  }
}

String _formatDate(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

String _formatDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return s == 0 ? '${m}m' : '${m}m ${s}s';
}

Color _ratingColor(InsightRating rating) {
  switch (rating) {
    case InsightRating.strong:
      return _accentSquat;
    case InsightRating.ok:
      return _accentPushup;
    case InsightRating.needsWork:
      return const Color(0xFFFF6B6B);
  }
}

/// Full metrics for one completed set, with insights and delete.
class SessionDetailScreen extends StatelessWidget {
  const SessionDetailScreen({super.key, required this.session});

  final WorkoutSession session;

  Future<void> _confirmDelete(BuildContext context) async {
    final id = session.id;
    if (id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF12161D),
        title: const Text('Delete this set?'),
        content: const Text('This removes the set from your records.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await context.read<SessionService>().deleteSession(id);
    if (!context.mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete set')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentFor(session.exercise);
    final report = SessionInsights.forSession(session);
    final depthStd = session.depthVariance == null
        ? null
        : math.sqrt(math.max(0, session.depthVariance!));

    return Scaffold(
      backgroundColor: const Color(0xFF090B0F),
      appBar: AppBar(
        title: Text(session.exercise.displayName),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              _formatDate(session.endedAt),
              style: TextStyle(color: Colors.white.withValues(alpha: 0.68)),
            ),
            const SizedBox(height: 16),
            _Panel(
              child: Row(
                children: [
                  _HeroStat(label: 'Reps', value: '${session.reps}', color: accent),
                  _HeroStat(
                    label: 'Good',
                    value: '${session.goodReps}',
                    color: accent,
                  ),
                  _HeroStat(
                    label: 'Form',
                    value: '${session.formScore.round()}',
                    color: accent,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Insights',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    report.headline,
                    style: const TextStyle(color: Colors.white70, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  for (var i = 0; i < report.metrics.length; i++) ...[
                    _InsightMetricBlock(metric: report.metrics[i]),
                    if (i < report.metrics.length - 1)
                      const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Panel(
              child: Column(
                children: [
                  _DetailRow(
                    label: 'Duration',
                    value: _formatDuration(session.durationSeconds),
                  ),
                  _DetailRow(
                    label: 'Points earned',
                    value: '${session.pointsEarned}',
                  ),
                  _DetailRow(
                    label: 'Avg primary angle',
                    value: session.avgPrimaryAngle == null
                        ? '--'
                        : '${session.avgPrimaryAngle!.round()} deg',
                  ),
                  _DetailRow(
                    label: 'Depth consistency (std)',
                    value: depthStd == null
                        ? '--'
                        : '${depthStd.toStringAsFixed(1)} deg',
                  ),
                  _DetailRow(
                    label: 'Avg tempo',
                    value: session.avgTempoSeconds == null
                        ? '--'
                        : '${session.avgTempoSeconds!.toStringAsFixed(1)}s',
                  ),
                  _DetailRow(
                    label: 'Avg symmetry',
                    value: session.avgSymmetry == null
                        ? '--'
                        : '${session.avgSymmetry!.toStringAsFixed(1)} deg',
                    isLast: true,
                  ),
                ],
              ),
            ),
            if (session.id != null) ...[
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => _confirmDelete(context),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete set'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InsightMetricBlock extends StatelessWidget {
  const _InsightMetricBlock({required this.metric});

  final SessionMetricInsight metric;

  @override
  Widget build(BuildContext context) {
    final color = _ratingColor(metric.rating);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                metric.title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                metric.ratingLabel,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          metric.summary,
          style: const TextStyle(color: Colors.white70, height: 1.35),
        ),
        const SizedBox(height: 4),
        Text(
          metric.tip,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.55),
            fontSize: 13,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: Colors.white70)),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF12161D),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: child,
    );
  }
}
