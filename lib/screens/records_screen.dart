import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../logic/exercise_type.dart';
import '../services/gamification_service.dart';
import '../services/goal_suggestions.dart';
import '../services/goals_service.dart';
import '../services/session_insights.dart';
import '../services/session_service.dart';
import 'session_detail_screen.dart';
import 'squat_counter_screen.dart';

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

void _openSessionDetail(BuildContext context, WorkoutSession session) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SessionDetailScreen(session: session),
    ),
  );
}

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  /// Null means All exercises.
  ExerciseType? _filter;

  List<WorkoutSession> _filtered(List<WorkoutSession> sessions) {
    if (_filter == null) return sessions;
    return [for (final s in sessions) if (s.exercise == _filter) s];
  }

  List<ExerciseType> get _bestExercises {
    if (_filter != null) return [_filter!];
    return ExerciseType.values;
  }

  @override
  Widget build(BuildContext context) {
    final sessions = context.watch<SessionService>();
    final filtered = _filtered(sessions.recent);

    final records = [
      for (final exercise in _bestExercises)
        _RecordData(
          exercise: exercise,
          reps: sessions.bestReps[exercise] ?? 0,
          date: _bestDate(sessions, exercise),
          score: _bestScore(sessions, exercise),
          accent: _accentFor(exercise),
          bestSession: sessions.bestSessionFor(exercise),
        ),
    ];

    return _PrototypeScaffold(
      embedded: widget.embedded,
      title: 'Records',
      subtitle: 'Highest reps by exercise',
      children: [
        _SummaryStrip(sessions: filtered),
        _ExerciseFilterChips(
          selected: _filter,
          onChanged: (value) => setState(() => _filter = value),
        ),
        const _SectionHeader('Personal Bests'),
        if (sessions.loading)
          const _LoadingCard(text: 'Loading records...')
        else ...[
          for (final record in records)
            _RecordCard(
              record: record,
              onTap: record.bestSession == null
                  ? null
                  : () => _openSessionDetail(context, record.bestSession!),
            ),
          const SizedBox(height: 16),
          const _SectionHeader('Recent Sessions'),
          if (filtered.isEmpty)
            const _NoteCard(
              icon: Icons.fitness_center,
              title: 'No sets yet',
              body:
                  'Finish a set on the counter and tap End Set to set your first record.',
            )
          else
            for (final session in filtered)
              _SessionRow(
                session: session,
                onTap: () => _openSessionDetail(context, session),
              ),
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
    final best = sessions.bestSessionFor(exercise);
    return best == null ? 'No sets yet' : _relativeDate(best.endedAt);
  }

  int _bestScore(SessionService sessions, ExerciseType exercise) {
    return sessions.bestSessionFor(exercise)?.formScore.round() ?? 0;
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.sessions});

  final List<WorkoutSession> sessions;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final weekStart = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final thisWeek = [
      for (final s in sessions)
        if (!s.endedAt.isBefore(weekStart)) s,
    ];
    final weekSets = thisWeek.length;
    final totalReps = sessions.fold<int>(0, (sum, s) => sum + s.reps);
    final bestForm = sessions.isEmpty
        ? 0
        : sessions
            .map((s) => s.formScore)
            .reduce((a, b) => a > b ? a : b)
            .round();

    return _Panel(
      child: Row(
        children: [
          _SummaryStat(label: 'This week', value: '$weekSets sets'),
          _SummaryStat(label: 'Total reps', value: '$totalReps'),
          _SummaryStat(label: 'Best form', value: sessions.isEmpty ? '--' : '$bestForm'),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ExerciseFilterChips extends StatelessWidget {
  const _ExerciseFilterChips({
    required this.selected,
    required this.onChanged,
  });

  final ExerciseType? selected;
  final ValueChanged<ExerciseType?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterChip(
            label: 'All',
            selected: selected == null,
            color: Colors.white70,
            onTap: () => onChanged(null),
          ),
          const SizedBox(width: 8),
          for (final exercise in ExerciseType.values) ...[
            _FilterChip(
              label: exercise.displayName,
              selected: selected == exercise,
              color: _accentFor(exercise),
              onTap: () => onChanged(exercise),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.22) : const Color(0xFF12161D),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? color : Colors.white.withValues(alpha: 0.12),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? color : Colors.white70,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session, this.onTap});

  final WorkoutSession session;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: _Panel(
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
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: Colors.white38, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class FormInsightsScreen extends StatefulWidget {
  const FormInsightsScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  State<FormInsightsScreen> createState() => _FormInsightsScreenState();
}

class _FormInsightsScreenState extends State<FormInsightsScreen> {
  ExerciseType? _filter;

  List<WorkoutSession> _filtered(List<WorkoutSession> sessions) {
    if (_filter == null) return sessions;
    return [for (final s in sessions) if (s.exercise == _filter) s];
  }

  Color _colorForMetric(String title) {
    switch (title) {
      case 'Depth consistency':
        return _accentSquat;
      case 'Tempo':
      case 'Tempo consistency':
        return _accentPushup;
      case 'Left/right symmetry':
        return _accentDeadlift;
      default:
        return _accentSquat;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = context.watch<SessionService>();
    final filtered = _filtered(sessions.recent);
    final report = SessionInsights.forSessions(filtered);
    final hasData = filtered.isNotEmpty;

    return _PrototypeScaffold(
      embedded: widget.embedded,
      title: 'Fitness Insights',
      subtitle: 'Understand your form by set',
      children: [
        _ExerciseFilterChips(
          selected: _filter,
          onChanged: (value) => setState(() => _filter = value),
        ),
        if (sessions.loading)
          const _LoadingCard(text: 'Loading insights...')
        else if (!hasData)
          const _NoteCard(
            icon: Icons.auto_graph,
            title: 'No data yet',
            body:
                'Complete a few sets to unlock form insights. Depth, tempo, and symmetry are explained from your saved reps.',
          )
        else ...[
          _OverviewCard(report: report),
          const _SectionHeader('Movement Quality'),
          for (final metric in report.metrics)
            if (metric.title != 'Good reps')
              _InsightCard(
                data: _InsightData(
                  metric.title,
                  metric.score,
                  _colorForMetric(metric.title),
                  ratingLabel: metric.ratingLabel,
                  summary: metric.summary,
                ),
              ),
          const SizedBox(height: 8),
          const _SectionHeader('Form Breakdown'),
          _MetricRow(
            label: 'Average depth (primary angle)',
            value: report.avgPrimaryAngle == null
                ? '--'
                : '${report.avgPrimaryAngle!.round()} deg',
            color: _accentSquat,
            meaning:
                'How deep you go on average — smaller knee/hip angles usually mean deeper squats or hinges.',
          ),
          _MetricRow(
            label: 'Average tempo',
            value: report.avgTempoSeconds == null
                ? '--'
                : '${report.avgTempoSeconds!.toStringAsFixed(1)}s',
            color: _accentPushup,
            meaning: 'Seconds per rep on average — steadier is usually better.',
          ),
          _MetricRow(
            label: 'Symmetry',
            value: report.avgSymmetry == null
                ? '--'
                : '${report.avgSymmetry!.toStringAsFixed(1)} deg',
            color: _accentDeadlift,
            meaning:
                'Left/right difference — closer to 0° means more even sides.',
          ),
          const SizedBox(height: 8),
          const _SectionHeader('Recent sets'),
          for (final session in filtered.take(12))
            _SessionRow(
              session: session,
              onTap: () => _openSessionDetail(context, session),
            ),
        ],
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.report});

  final SessionInsightReport report;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Overall form',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              Text(
                '${report.overallFormScore.round()}',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: _accentSquat,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            report.headline,
            style: const TextStyle(color: Colors.white70, height: 1.35),
          ),
          if (report.metrics.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              report.metrics.first.summary,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  bool _showAllCompleted = false;

  void _openCounter(ExerciseType exercise) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SquatCounterScreen(initialExercise: exercise),
      ),
    );
  }

  void _showAddGoalSheet(BuildContext context) {
    final bests = context.read<SessionService>().bestReps;
    final goals = context.read<GoalsService>();
    final sessions = context.read<SessionService>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF10151C),
      showDragHandle: true,
      builder: (sheetContext) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: goals),
          ChangeNotifierProvider.value(value: sessions),
        ],
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: _AddGoalSheet(bestReps: bests),
        ),
      ),
    );
  }

  Future<void> _acceptSuggestion(GoalSuggestion suggestion) async {
    final goals = context.read<GoalsService>();
    final id = await goals.addGoal(
      suggestion.exercise,
      suggestion.title,
      suggestion.targetReps,
      setAsFocus: true,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          id == null
              ? (goals.error ?? 'Could not add goal')
              : 'Goal added',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final goalsService = context.watch<GoalsService>();
    final gamification = context.watch<GamificationService>();
    final sessions = context.watch<SessionService>();

    final active = goalsService.activeGoals;
    final completed = goalsService.completedGoals;
    final focus = goalsService.focusGoal;
    final otherActive = [
      for (final g in active)
        if (g.id != focus?.id) g,
    ];
    final visibleCompleted = _showAllCompleted
        ? completed
        : completed.take(3).toList();

    final suggestions = GoalSuggestions.fromBests(
      bestReps: sessions.bestReps,
      activeGoals: active,
    );

    final dailyChallenges = [
      for (final c in gamification.challenges)
        if (c.challenge.isDaily) c,
    ];
    final weeklyChallenges = [
      for (final c in gamification.challenges)
        if (!c.challenge.isDaily) c,
    ].take(2).toList();

    final streak = gamification.profile?.currentStreak ?? 0;

    return _PrototypeScaffold(
      embedded: widget.embedded,
      title: 'Goals',
      subtitle: 'Stay focused on one target',
      children: [
        _MotivationStrip(streak: streak, activeCount: active.length),
        _FocusGoalCard(
          goal: focus,
          onStart: focus == null ? null : () => _openCounter(focus.exercise),
          onPickFirst: active.isEmpty
              ? null
              : () => goalsService.setFocusGoal(active.first.id!),
        ),
        if (dailyChallenges.isNotEmpty || weeklyChallenges.isNotEmpty) ...[
          const _SectionHeader("Today's challenges"),
          for (final cp in dailyChallenges) _ChallengeCard(progress: cp),
          if (weeklyChallenges.isNotEmpty) ...[
            const SizedBox(height: 4),
            const _SectionHeader('This week'),
            for (final cp in weeklyChallenges) _ChallengeCard(progress: cp),
          ],
        ],
        if (suggestions.isNotEmpty) ...[
          const _SectionHeader('Suggested'),
          for (final s in suggestions)
            _SuggestionCard(
              suggestion: s,
              onAccept: () => _acceptSuggestion(s),
            ),
        ],
        _AddGoalButton(onTap: () => _showAddGoalSheet(context)),
        if (goalsService.loading)
          const _LoadingCard(text: 'Loading goals...')
        else ...[
          if (otherActive.isNotEmpty) ...[
            const _SectionHeader('Other active'),
            for (final goal in otherActive)
              _GoalCard(
                goal: goal,
                isFocus: false,
                onFocus: goal.id == null
                    ? null
                    : () => goalsService.setFocusGoal(goal.id!),
                onDelete: goal.id == null
                    ? null
                    : () => goalsService.deleteGoal(goal.id!),
                onStart: () => _openCounter(goal.exercise),
              ),
          ] else if (active.isEmpty)
            const _NoteCard(
              icon: Icons.flag,
              title: 'No active goals',
              body:
                  'Pick a suggestion or add a goal. Progress updates every time you tap End Set.',
            ),
          if (completed.isNotEmpty) ...[
            const SizedBox(height: 8),
            const _SectionHeader('Completed'),
            for (final goal in visibleCompleted)
              _GoalCard(
                goal: goal,
                completed: true,
                onDelete: goal.id == null
                    ? null
                    : () => goalsService.deleteGoal(goal.id!),
              ),
            if (completed.length > 3)
              TextButton(
                onPressed: () =>
                    setState(() => _showAllCompleted = !_showAllCompleted),
                child: Text(
                  _showAllCompleted
                      ? 'Show less'
                      : 'Show all (${completed.length})',
                  style: const TextStyle(color: Colors.white70),
                ),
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
}

class _MotivationStrip extends StatelessWidget {
  const _MotivationStrip({
    required this.streak,
    required this.activeCount,
  });

  final int streak;
  final int activeCount;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          const Icon(Icons.local_fire_department,
              color: Color(0xFFFF6B35), size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              streak <= 0
                  ? 'Start a streak — finish a set today'
                  : '$streak day streak',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            '$activeCount active',
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _FocusGoalCard extends StatelessWidget {
  const _FocusGoalCard({
    required this.goal,
    this.onStart,
    this.onPickFirst,
  });

  final Goal? goal;
  final VoidCallback? onStart;
  final VoidCallback? onPickFirst;

  @override
  Widget build(BuildContext context) {
    if (goal == null) {
      return _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Focus',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pick one goal to stay locked in. Suggestions below get you started fast.',
              style: TextStyle(color: Colors.white70, height: 1.35),
            ),
            if (onPickFirst != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: onPickFirst,
                child: const Text('Use first active goal'),
              ),
            ],
          ],
        ),
      );
    }

    final remaining = (goal!.targetReps - goal!.currentReps).clamp(0, 999999);
    final accent = _accentFor(goal!.exercise);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.star, color: accent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Focus',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              Text(
                '${(goal!.progress * 100).round()}%',
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            goal!.title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 4),
          Text(
            '${goal!.exercise.displayName}  ·  '
            '${goal!.currentReps}/${goal!.targetReps} reps',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: goal!.progress,
            minHeight: 10,
            borderRadius: BorderRadius.circular(8),
            color: accent,
            backgroundColor: Colors.white.withValues(alpha: 0.08),
          ),
          const SizedBox(height: 10),
          Text(
            remaining == 0
                ? 'Ready to finish — crush this set.'
                : 'Do ~$remaining more ${goal!.exercise.displayName.toLowerCase()} reps to finish.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: accent),
              onPressed: onStart,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start set'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.progress});

  final ChallengeProgress progress;

  @override
  Widget build(BuildContext context) {
    final c = progress.challenge;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  c.title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (progress.completed)
                const Icon(Icons.check_circle, color: _accentSquat, size: 18)
              else
                Text(
                  '${progress.progress}/${c.target}',
                  style: const TextStyle(color: Colors.white70),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            c.description,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: progress.fraction,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: progress.completed ? _accentSquat : _accentPushup,
            backgroundColor: Colors.white.withValues(alpha: 0.08),
          ),
        ],
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.suggestion,
    required this.onAccept,
  });

  final GoalSuggestion suggestion;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final accent = _accentFor(suggestion.exercise);
    return Material(
      color: const Color(0xFF12161D),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onAccept,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              Icon(Icons.bolt, color: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      suggestion.title,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${suggestion.exercise.displayName} · ${suggestion.targetReps} reps',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onAccept,
                child: const Text('Add'),
              ),
            ],
          ),
        ),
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
  const _AddGoalSheet({required this.bestReps});

  final Map<ExerciseType, int> bestReps;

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

  List<int> get _quickTargets {
    final best = widget.bestReps[_exercise] ?? 0;
    final beat = best > 0 ? best + 5 : 15;
    return {10, 20, beat}.toList()..sort();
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
              key: ValueKey(_exercise),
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
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final t in _quickTargets)
                  ActionChip(
                    label: Text('$t'),
                    onPressed: () => setState(
                      () => _targetController.text = '$t',
                    ),
                  ),
              ],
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
    final goals = context.read<GoalsService>();
    final id = await goals.addGoal(
      _exercise,
      _titleController.text,
      target,
      setAsFocus: true,
    );
    if (!mounted) return;
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(goals.error ?? 'Could not add goal')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Goal added')),
    );
    Navigator.of(context).pop();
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
    this.bestSession,
  });

  final ExerciseType exercise;
  final int reps;
  final String date;
  final int score;
  final Color accent;
  final WorkoutSession? bestSession;
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.record, this.onTap});

  final _RecordData record;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: _Panel(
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
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: Colors.white38, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InsightData {
  const _InsightData(
    this.title,
    this.value,
    this.color, {
    required this.ratingLabel,
    required this.summary,
  });

  final String title;
  final double value;
  final Color color;
  final String ratingLabel;
  final String summary;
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
          Row(
            children: [
              Expanded(
                child: Text(
                  data.title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                data.ratingLabel,
                style: TextStyle(
                  color: data.color,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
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
            '${(data.value * 100).round()}% · ${data.summary}',
            style: const TextStyle(color: Colors.white70, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.goal,
    this.completed = false,
    this.isFocus = false,
    this.onFocus,
    this.onDelete,
    this.onStart,
  });

  final Goal goal;
  final bool completed;
  final bool isFocus;
  final VoidCallback? onFocus;
  final VoidCallback? onDelete;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final accent = _accentFor(goal.exercise);
    final remaining = (goal.targetReps - goal.currentReps).clamp(0, 999999);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.exercise.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (completed)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child:
                      Icon(Icons.check_circle, color: _accentSquat, size: 18),
                ),
              Text(
                '${(goal.progress * 100).round()}%',
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (onFocus != null)
                InkWell(
                  onTap: onFocus,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Icon(
                      isFocus ? Icons.star : Icons.star_border,
                      color: isFocus ? accent : Colors.white38,
                      size: 20,
                    ),
                  ),
                ),
              if (onDelete != null)
                InkWell(
                  onTap: onDelete,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 10),
                    child: Icon(Icons.delete_outline,
                        color: Colors.white38, size: 18),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(goal.title, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 4),
          Text(
            completed
                ? '${goal.currentReps}/${goal.targetReps} reps'
                : '${goal.currentReps}/${goal.targetReps}  ·  $remaining left',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: goal.progress,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: completed ? _accentSquat : accent,
            backgroundColor: Colors.white.withValues(alpha: 0.08),
          ),
          if (onStart != null && !completed) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onStart,
                child: const Text('Start set'),
              ),
            ),
          ],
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
    this.meaning,
  });

  final String label;
  final String value;
  final Color color;
  final String? meaning;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
          if (meaning != null) ...[
            const SizedBox(height: 8),
            Text(
              meaning!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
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
