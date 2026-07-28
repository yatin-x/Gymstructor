import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../logic/exercise_type.dart';
import '../services/gamification_service.dart';
import '../services/goals_service.dart';
import '../services/points_engine.dart';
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

String _relativeDate(DateTime dt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '$diff days ago';
  return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}

/// Gamification summary: level + XP progress + streak. Shown at the top of the
/// Records tab.
class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader();

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<GamificationService>().profile;
    final xp = profile?.xp ?? 0;
    final level = profile?.level ?? 1;
    final into = PointsEngine.xpIntoLevel(xp);
    final span = math.max(1, PointsEngine.xpSpanOfLevel(xp));
    final streak = profile?.currentStreak ?? 0;
    final longest = profile?.longestStreak ?? 0;

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _MetricBadge(label: 'L$level', color: _accentSquat),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Level progress',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: into / span,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                      color: _accentSquat,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$xp XP',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.local_fire_department,
                  color: Color(0xFFFF6B35), size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$streak day streak  |  best $longest',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class RecordsScreen extends StatelessWidget {
  const RecordsScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final sessions = context.watch<SessionService>();

    final records = [
      for (final exercise in ExerciseType.values)
        _RecordData(
          exercise: exercise,
          reps: sessions.bestReps[exercise] ?? 0,
          date: _bestDate(sessions, exercise),
          score: _bestScore(sessions, exercise),
          accent: _accentFor(exercise),
        ),
    ];

    return _PrototypeScaffold(
      embedded: embedded,
      title: 'Records',
      subtitle: 'Highest reps by exercise',
      children: [
        const _ProgressHeader(),
        const _SectionHeader('Personal Bests'),
        if (sessions.loading)
          const _LoadingCard(text: 'Loading records...')
        else ...[
          for (final record in records) _RecordCard(record: record),
          const SizedBox(height: 16),
          const _SectionHeader('Recent Sessions'),
          if (sessions.recent.isEmpty)
            const _NoteCard(
              icon: Icons.fitness_center,
              title: 'No sets yet',
              body:
                  'Finish a set on the counter and tap End Set to set your first record.',
            )
          else
            for (final session in sessions.recent.take(10))
              _SessionRow(session: session),
          if (sessions.error != null)
            _NoteCard(
              icon: Icons.cloud_off,
              title: 'Offline',
              body: sessions.error!,
            ),
        ],
      ],
    );
  }

  String _bestDate(SessionService sessions, ExerciseType exercise) {
    WorkoutSession? best;
    for (final s in sessions.recent) {
      if (s.exercise == exercise && (best == null || s.reps > best.reps)) {
        best = s;
      }
    }
    return best == null ? 'No sets yet' : _relativeDate(best.endedAt);
  }

  int _bestScore(SessionService sessions, ExerciseType exercise) {
    WorkoutSession? best;
    for (final s in sessions.recent) {
      if (s.exercise == exercise && (best == null || s.reps > best.reps)) {
        best = s;
      }
    }
    return best?.formScore.round() ?? 0;
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session});

  final WorkoutSession session;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          _MetricBadge(
            label: session.exercise.shortName,
            color: _accentFor(session.exercise),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.exercise.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${_relativeDate(session.endedAt)}  |  '
                  'Form ${session.formScore.round()}  |  '
                  '${session.goodReps}/${session.reps} good',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${session.reps}',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(width: 4),
          const Text('reps', style: TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

class FormInsightsScreen extends StatelessWidget {
  const FormInsightsScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final sessions = context.watch<SessionService>();
    final recent = sessions.recent;

    // Aggregate real metrics from saved per-set data.
    final depthValues = [
      for (final s in recent)
        if (s.depthVariance != null) math.sqrt(math.max(0, s.depthVariance!)),
    ];
    final avgDepthStd =
        depthValues.isEmpty ? null : depthValues.reduce((a, b) => a + b) / depthValues.length;
    // Consistency: lower std -> higher score. 15 deg std maps to 0.
    final depthConsistency =
        avgDepthStd == null ? null : (1 - (avgDepthStd / 15.0)).clamp(0.0, 1.0);

    final tempoValues = [
      for (final s in recent)
        if (s.avgTempoSeconds != null) s.avgTempoSeconds!,
    ];
    final avgTempo = tempoValues.isEmpty
        ? null
        : tempoValues.reduce((a, b) => a + b) / tempoValues.length;
    double? tempoConsistency;
    if (tempoValues.length >= 2) {
      final mean = avgTempo!;
      final variance = tempoValues
              .map((t) => (t - mean) * (t - mean))
              .reduce((a, b) => a + b) /
          tempoValues.length;
      final std = math.sqrt(variance);
      tempoConsistency = (1 - (std / 1.5)).clamp(0.0, 1.0);
    }

    final symValues = [
      for (final s in recent)
        if (s.avgSymmetry != null) s.avgSymmetry!,
    ];
    final avgSym = symValues.isEmpty
        ? null
        : symValues.reduce((a, b) => a + b) / symValues.length;
    final symmetryScore =
        avgSym == null ? null : (1 - (avgSym / 25.0)).clamp(0.0, 1.0);

    final avgDepthAngle = () {
      final values = [
        for (final s in recent)
          if (s.avgPrimaryAngle != null) s.avgPrimaryAngle!,
      ];
      return values.isEmpty
          ? null
          : values.reduce((a, b) => a + b) / values.length;
    }();

    final hasData = recent.isNotEmpty;

    return _PrototypeScaffold(
      embedded: embedded,
      title: 'Fitness Insights',
      subtitle: 'Movement quality and form metrics',
      children: [
        const _SectionHeader('Movement Quality'),
        if (sessions.loading)
          const _LoadingCard(text: 'Loading insights...')
        else if (!hasData)
          const _NoteCard(
            icon: Icons.auto_graph,
            title: 'No data yet',
            body:
                'Complete a few sets to unlock form insights. Depth consistency, tempo, and symmetry are computed from your saved reps.',
          )
        else ...[
          _InsightCard(
            data: _InsightData(
              'Depth consistency',
              depthConsistency ?? 0,
              _accentSquat,
            ),
          ),
          _InsightCard(
            data: _InsightData(
              'Tempo consistency',
              tempoConsistency ?? (recent.length < 2 ? 0 : 0.5),
              const Color(0xFF4EA1FF),
            ),
          ),
          _InsightCard(
            data: _InsightData(
              'Left/right symmetry',
              symmetryScore ?? 0,
              const Color(0xFFFFB020),
            ),
          ),
          const SizedBox(height: 16),
          const _SectionHeader('Form Breakdown'),
          _MetricRow(
            label: 'Average depth (primary angle)',
            value: avgDepthAngle == null
                ? '--'
                : '${avgDepthAngle.round()}°',
            color: _accentSquat,
          ),
          _MetricRow(
            label: 'Average tempo',
            value: avgTempo == null ? '--' : '${avgTempo.toStringAsFixed(1)}s',
            color: const Color(0xFF4EA1FF),
          ),
          _MetricRow(
            label: 'Symmetry score',
            value: symmetryScore == null
                ? '--'
                : '${(symmetryScore * 100).round()}%',
            color: const Color(0xFFFFB020),
          ),
          const SizedBox(height: 16),
          _NoteCard(
            icon: Icons.insights,
            title: 'Based on ${recent.length} set${recent.length == 1 ? '' : 's'}',
            body:
                'These metrics update as you train. More consistent depth, steadier tempo, and tighter left/right symmetry raise your scores.',
          ),
        ],
      ],
    );
  }
}

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final goalsService = context.watch<GoalsService>();
    final goals = goalsService.goals;
    final active = goals.where((g) => !g.completed).toList();
    final completed = goals.where((g) => g.completed).toList();

    return _PrototypeScaffold(
      embedded: embedded,
      title: 'Goals',
      subtitle: 'Planned progress targets',
      children: [
        _AddGoalButton(onTap: () => _showAddGoalSheet(context)),
        if (goalsService.loading)
          const _LoadingCard(text: 'Loading goals...')
        else ...[
          const _SectionHeader('Active Goals'),
          if (active.isEmpty)
            const _NoteCard(
              icon: Icons.flag,
              title: 'No active goals',
              body:
                  'Add a goal above and progress updates automatically every time you finish a set.',
            )
          else
            for (final goal in active)
              _GoalCard(
                data: _GoalData(
                  goal.exercise.displayName,
                  goal.title,
                  goal.currentReps,
                  goal.targetReps,
                  _accentFor(goal.exercise),
                ),
                completed: false,
                onDelete: goal.id == null
                    ? null
                    : () => context.read<GoalsService>().deleteGoal(goal.id!),
              ),
          if (completed.isNotEmpty) ...[
            const SizedBox(height: 16),
            const _SectionHeader('Completed'),
            for (final goal in completed)
              _GoalCard(
                data: _GoalData(
                  goal.exercise.displayName,
                  goal.title,
                  goal.currentReps,
                  goal.targetReps,
                  _accentFor(goal.exercise),
                ),
                completed: true,
                onDelete: goal.id == null
                    ? null
                    : () => context.read<GoalsService>().deleteGoal(goal.id!),
              ),
          ],
          if (goalsService.error != null)
            _NoteCard(
              icon: Icons.cloud_off,
              title: 'Offline',
              body: goalsService.error!,
            ),
        ],
      ],
    );
  }

  void _showAddGoalSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF10151C),
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: const _AddGoalSheet(),
      ),
    );
  }
}

class _AddGoalButton extends StatelessWidget {
  const _AddGoalButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: _accentSquat,
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        onPressed: onTap,
        icon: const Icon(Icons.add),
        label: const Text('Add Goal'),
      ),
    );
  }
}

class _AddGoalSheet extends StatefulWidget {
  const _AddGoalSheet();

  @override
  State<_AddGoalSheet> createState() => _AddGoalSheetState();
}

class _AddGoalSheetState extends State<_AddGoalSheet> {
  ExerciseType _exercise = ExerciseType.squat;
  final _titleController = TextEditingController();
  final _targetController = TextEditingController(text: '20');

  @override
  void dispose() {
    _titleController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'New Goal',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<ExerciseType>(
              initialValue: _exercise,
              decoration: const InputDecoration(labelText: 'Exercise'),
              items: [
                for (final e in ExerciseType.values)
                  DropdownMenuItem(value: e, child: Text(e.displayName)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _exercise = value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Title (optional)',
                hintText: 'e.g. 20 clean reps',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _targetController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target reps',
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _accentSquat),
                onPressed: _save,
                child: const Text('Save Goal'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final target = int.tryParse(_targetController.text.trim()) ?? 0;
    if (target <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a target greater than 0')),
      );
      return;
    }
    await context
        .read<GoalsService>()
        .addGoal(_exercise, _titleController.text, target);
    if (mounted) Navigator.of(context).pop();
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 14),
          Text(text, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

class _PrototypeScaffold extends StatelessWidget {
  const _PrototypeScaffold({
    required this.embedded,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final bool embedded;
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (embedded) {
      return ColoredBox(
        color: const Color(0xFF090B0F),
        child: SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 104),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style:
                          TextStyle(color: Colors.white.withValues(alpha: 0.68)),
                    ),
                  ],
                );
              }
              return children[index - 1];
            },
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemCount: children.length + 1,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 104),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Text(
                subtitle,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.68)),
              );
            }
            return children[index - 1];
          },
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemCount: children.length + 1,
        ),
      ),
    );
  }
}

class _RecordData {
  const _RecordData({
    required this.exercise,
    required this.reps,
    required this.date,
    required this.score,
    required this.accent,
  });

  final ExerciseType exercise;
  final int reps;
  final String date;
  final int score;
  final Color accent;
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.record});

  final _RecordData record;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          _MetricBadge(
            label: record.exercise.shortName,
            color: record.accent,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.exercise.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${record.date}  |  Form score ${record.score}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${record.reps}',
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
          ),
          const SizedBox(width: 4),
          const Text('reps', style: TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

class _InsightData {
  const _InsightData(this.title, this.value, this.color);

  final String title;
  final double value;
  final Color color;
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.data});

  final _InsightData data;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(data.title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: data.value,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: data.color,
            backgroundColor: Colors.white.withValues(alpha: 0.08),
          ),
          const SizedBox(height: 8),
          Text(
            '${(data.value * 100).round()}% score',
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _GoalData {
  const _GoalData(
      this.exercise, this.title, this.current, this.target, this.color);

  final String exercise;
  final String title;
  final int current;
  final int target;
  final Color color;
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.data,
    this.completed = false,
    this.onDelete,
  });

  final _GoalData data;
  final bool completed;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final value =
        data.target <= 0 ? 0.0 : (data.current / data.target).clamp(0.0, 1.0);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  data.exercise,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (completed)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.check_circle, color: _accentSquat, size: 18),
                ),
              Text('${data.current}/${data.target}'),
              if (onDelete != null)
                InkWell(
                  onTap: onDelete,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 12),
                    child: Icon(Icons.delete_outline,
                        color: Colors.white38, size: 18),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(data.title, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: value,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: completed ? _accentSquat : data.color,
            backgroundColor: Colors.white.withValues(alpha: 0.08),
          ),
        ],
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white70),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(body, style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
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

class _MetricBadge extends StatelessWidget {
  const _MetricBadge({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w900),
      ),
    );
  }
}
