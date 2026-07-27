import 'package:flutter/material.dart';

import '../logic/exercise_type.dart';
import 'records_screen.dart'
    show FormInsightsScreen, GoalsScreen, RecordsScreen;
import 'squat_counter_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090B0F),
      body: Stack(
        children: [
          Positioned.fill(child: _TabSurface(child: _currentPage)),
          Positioned(
            left: 18,
            right: 18,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: _FloatingBottomNav(
                selectedIndex: _selectedIndex,
                onChanged: (index) {
                  if (index == 2) {
                    _showStartSheet(context);
                    return;
                  }
                  setState(() => _selectedIndex = index);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget get _currentPage {
    return switch (_selectedIndex) {
      1 => const RecordsScreen(embedded: true),
      3 => const FormInsightsScreen(embedded: true),
      4 => const GoalsScreen(embedded: true),
      _ => const _HomeTab(),
    };
  }
}

class _TabSurface extends StatelessWidget {
  const _TabSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: ColoredBox(
        color: const Color(0xFF090B0F),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: IconTheme.merge(
            data: const IconThemeData(color: Colors.white),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF090B0F),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 780;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 104),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Header(),
                      const SizedBox(height: 20),
                      _StartPanel(wide: wide),
                      const SizedBox(height: 18),
                      _ExerciseGrid(wide: wide),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FloatingBottomNav extends StatelessWidget {
  const _FloatingBottomNav({
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    const items = [
      _NavItem(icon: Icons.home, label: 'Home'),
      _NavItem(icon: Icons.emoji_events, label: 'Records'),
      _NavItem(icon: Icons.add, label: ''),
      _NavItem(icon: Icons.fitness_center, label: 'Insights'),
      _NavItem(icon: Icons.flag, label: 'Goals'),
    ];

    return SizedBox(
      height: 66,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 430),
          height: 66,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF6F6F6),
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var index = 0; index < items.length; index += 1)
                Expanded(
                  child: _BottomNavButton(
                    item: items[index],
                    selected: selectedIndex == index,
                    center: index == 2,
                    onTap: () => onChanged(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;
}

class _BottomNavButton extends StatelessWidget {
  const _BottomNavButton({
    required this.item,
    required this.selected,
    required this.center,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final bool center;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.black : const Color(0xFF8B8E96);
    if (center) {
      return Center(
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(Icons.add, color: Colors.black, size: 26),
          ),
        ),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(26),
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(item.icon, color: color, size: 23),
          const SizedBox(height: 3),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFF18A058),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.fitness_center, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Form Coach',
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Reps, form, and corrective skeletons',
                style: textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.68),
                ),
              ),
            ],
          ),
        ),
        const _StatusChip(label: 'Prototype', icon: Icons.science),
      ],
    );
  }
}

class _StartPanel extends StatelessWidget {
  const _StartPanel({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    const copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Start a live set',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 6),
        Text(
          'Choose an exercise first, then the camera opens with the matching counter and form overlay.',
          style: TextStyle(color: Colors.white70),
        ),
      ],
    );
    final button = FilledButton.icon(
      onPressed: () => _openCounter(context, null),
      icon: const Icon(Icons.auto_awesome),
      label: const Text('Auto Detect'),
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF10151C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Expanded(child: copy),
                const SizedBox(width: 14),
                button,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                copy,
                const SizedBox(height: 14),
                button,
              ],
            ),
    );
  }
}

class _ExerciseGrid extends StatelessWidget {
  const _ExerciseGrid({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    const exercises = [
      _ExerciseCardData(
        exercise: ExerciseType.squat,
        icon: Icons.accessibility_new,
        accent: Color(0xFF18A058),
        metrics: 'Knee depth, spine, symmetry',
      ),
      _ExerciseCardData(
        exercise: ExerciseType.pushup,
        icon: Icons.sports_mma,
        accent: Color(0xFF4EA1FF),
        metrics: 'Elbow depth, plank line',
      ),
      _ExerciseCardData(
        exercise: ExerciseType.deadlift,
        icon: Icons.line_weight,
        accent: Color(0xFFFFB020),
        metrics: 'Hip hinge, brace, bar cue',
      ),
    ];

    if (!wide) {
      return Column(
        children: [
          for (final exercise in exercises) ...[
            SizedBox(
              height: 172,
              child: _ExerciseCard(data: exercise),
            ),
            const SizedBox(height: 12),
          ],
        ],
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: exercises.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: wide ? 3 : 1,
        mainAxisExtent: 172,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemBuilder: (context, index) => _ExerciseCard(data: exercises[index]),
    );
  }
}

class _ExerciseCardData {
  const _ExerciseCardData({
    required this.exercise,
    required this.icon,
    required this.accent,
    required this.metrics,
  });

  final ExerciseType exercise;
  final IconData icon;
  final Color accent;
  final String metrics;
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.data});

  final _ExerciseCardData data;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF12161D),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _openCounter(context, data.exercise),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: data.accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(data.icon, color: data.accent),
                  ),
                  const Spacer(),
                  Icon(Icons.arrow_forward, color: data.accent),
                ],
              ),
              const Spacer(),
              Text(
                data.exercise.displayName,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(data.metrics, style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.icon,
  });

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

void _openCounter(BuildContext context, ExerciseType? exercise) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SquatCounterScreen(initialExercise: exercise),
    ),
  );
}

void _showStartSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: const Color(0xFF10151C),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Start training',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              _StartSheetButton(
                icon: Icons.auto_awesome,
                title: 'Auto Detect',
                subtitle: 'Let the classifier detect your exercise',
                onTap: () {
                  Navigator.pop(context);
                  _openCounter(context, null);
                },
              ),
              _StartSheetButton(
                icon: Icons.accessibility_new,
                title: 'Squat',
                subtitle: 'Live reps and squat form overlay',
                onTap: () {
                  Navigator.pop(context);
                  _openCounter(context, ExerciseType.squat);
                },
              ),
              _StartSheetButton(
                icon: Icons.sports_mma,
                title: 'Push-up',
                subtitle: 'Elbow depth and plank checks',
                onTap: () {
                  Navigator.pop(context);
                  _openCounter(context, ExerciseType.pushup);
                },
              ),
              _StartSheetButton(
                icon: Icons.line_weight,
                title: 'Deadlift',
                subtitle: 'Hip hinge and back position checks',
                onTap: () {
                  Navigator.pop(context);
                  _openCounter(context, ExerciseType.deadlift);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _StartSheetButton extends StatelessWidget {
  const _StartSheetButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xFF171D26),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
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
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.64),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
