import 'package:flutter/material.dart';

import '../logic/exercise_type.dart';

class RecordsScreen extends StatelessWidget {
  const RecordsScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    const records = [
      _RecordData(
        exercise: ExerciseType.squat,
        reps: 18,
        date: 'Today',
        score: 91,
        accent: Color(0xFF18A058),
      ),
      _RecordData(
        exercise: ExerciseType.pushup,
        reps: 26,
        date: 'Prototype',
        score: 88,
        accent: Color(0xFF4EA1FF),
      ),
      _RecordData(
        exercise: ExerciseType.deadlift,
        reps: 12,
        date: 'Prototype',
        score: 84,
        accent: Color(0xFFFFB020),
      ),
    ];

    return _PrototypeScaffold(
      embedded: embedded,
      title: 'Records',
      subtitle: 'Highest reps by exercise',
      children: [
        for (final record in records) _RecordCard(record: record),
        const _NoteCard(
          icon: Icons.cloud_off,
          title: 'Local prototype',
          body:
              'These records are placeholder UI values.',
        ),
      ],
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
    const insights = [
      _InsightData('Squat depth consistency', 0.82, Color(0xFF18A058)),
      _InsightData('Knee tracking', 0.74, Color(0xFF4EA1FF)),
      _InsightData('Spine control', 0.68, Color(0xFFFFB020)),
      _InsightData('Rep tempo', 0.79, Color(0xFFE879F9)),
      _InsightData('Left/right symmetry', 0.71, Color(0xFF18A058)),
      _InsightData('Hip hinge quality', 0.65, Color(0xFF4EA1FF)),
    ];

    return _PrototypeScaffold(
      embedded: embedded,
      title: 'Fitness Insights',
      subtitle: 'Movement quality and form metrics',
      children: [
        const _SectionHeader('Movement Quality'),
        for (final insight in insights) _InsightCard(data: insight),
        const SizedBox(height: 16),
        const _SectionHeader('Form Breakdown'),
        const _MetricRow(
          label: 'Average depth',
          value: '92°',
          color: Color(0xFF18A058),
        ),
        const _MetricRow(
          label: 'Tempo consistency',
          value: '2.1s',
          color: Color(0xFF4EA1FF),
        ),
        const _MetricRow(
          label: 'Symmetry score',
          value: '85%',
          color: Color(0xFFFFB020),
        ),
        const SizedBox(height: 16),
        const _NoteCard(
          icon: Icons.auto_graph,
          title: 'Prototype data',
          body:
              'These metrics are placeholder values. Connect to saved PoseFeatures per rep to show real trends and improvement over time.',
        ),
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
    const goals = [
      _GoalData('Squat', '20 clean reps', 18, 20, Color(0xFF18A058)),
      _GoalData('Push-up', '30 reps unbroken', 21, 30, Color(0xFF4EA1FF)),
      _GoalData('Deadlift', '10 perfect hinges', 7, 10, Color(0xFFFFB020)),
    ];

    return _PrototypeScaffold(
      embedded: embedded,
      title: 'Goals',
      subtitle: 'Planned progress targets',
      children: [
        const _SectionHeader('Active Goals'),
        for (final goal in goals) _GoalCard(data: goal),
        const SizedBox(height: 16),
        const _SectionHeader('Coach Lab Features'),
        const _LabFeature(
          icon: Icons.view_in_ar,
          title: 'AI skeleton generator',
          description: 'Replace rule-based landmarks with a trained correct-form motion model.',
        ),
        const _LabFeature(
          icon: Icons.speed,
          title: 'Tempo coach',
          description: 'Detect rushed reps and guide controlled eccentric/concentric timing.',
        ),
        const _LabFeature(
          icon: Icons.warning_amber,
          title: 'Fatigue prediction',
          description: 'Use rep angle drift and speed changes to warn before form breaks.',
        ),
        const _LabFeature(
          icon: Icons.ios_share,
          title: 'Coach export',
          description: 'Package set summaries for a trainer or physiotherapist.',
        ),
        const SizedBox(height: 16),
        const _NoteCard(
          icon: Icons.flag,
          title: 'Prototype controls',
          body:
              'Goal editing and reminders are UI-only for now. Storage can be added without changing the camera pipeline.',
        ),
      ],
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
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.68)),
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
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${record.date}  |  Form score ${record.score}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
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
            '${(data.value * 100).round()}% prototype score',
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _GoalData {
  const _GoalData(this.exercise, this.title, this.current, this.target, this.color);

  final String exercise;
  final String title;
  final int current;
  final int target;
  final Color color;
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.data});

  final _GoalData data;

  @override
  Widget build(BuildContext context) {
    final value = data.current / data.target;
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
              Text('${data.current}/${data.target}'),
            ],
          ),
          const SizedBox(height: 6),
          Text(data.title, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: value,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: data.color,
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
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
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

class _LabFeature extends StatelessWidget {
  const _LabFeature({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF2EE66B)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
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
