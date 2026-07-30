import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:squat_rep_counter_app/data/in_memory_repository.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/screens/records_screen.dart';
import 'package:squat_rep_counter_app/services/focus_goal_store.dart';
import 'package:squat_rep_counter_app/services/gamification_service.dart';
import 'package:squat_rep_counter_app/services/goals_service.dart';
import 'package:squat_rep_counter_app/services/session_service.dart';

Future<void> _pumpGoals(
  WidgetTester tester, {
  required GoalsService goals,
  required GamificationService gamification,
  required SessionService sessions,
}) async {
  tester.view.physicalSize = const Size(720, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: goals),
        ChangeNotifierProvider.value(value: gamification),
        ChangeNotifierProvider.value(value: sessions),
      ],
      child: const MaterialApp(home: GoalsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Goals shows focus, challenges, and start set', (tester) async {
    final repo = InMemoryRepository();
    await repo.upsertProfile(const Profile(id: 'u1', currentStreak: 3));
    final goals = GoalsService(repo, focusStore: MemoryFocusGoalStore());
    final gamification = GamificationService(repo);
    final sessions = SessionService(repo);

    await goals.addGoal(ExerciseType.squat, 'Hit 20 squats', 20);
    await gamification.load();
    await sessions.refresh();
    await _pumpGoals(
      tester,
      goals: goals,
      gamification: gamification,
      sessions: sessions,
    );

    expect(find.text('Stay focused on one target'), findsOneWidget);
    expect(find.text('Focus'), findsWidgets);
    expect(find.text('Start set'), findsOneWidget);
    expect(find.text("Today's challenges"), findsOneWidget);
    expect(find.textContaining('day streak'), findsOneWidget);
  });

  testWidgets('Add Goal sheet saves through providers', (tester) async {
    final repo = InMemoryRepository();
    await repo.upsertProfile(const Profile(id: 'u1'));
    final goals = GoalsService(repo, focusStore: MemoryFocusGoalStore());
    final gamification = GamificationService(repo);
    final sessions = SessionService(repo);
    await gamification.load();
    await sessions.refresh();

    await _pumpGoals(
      tester,
      goals: goals,
      gamification: gamification,
      sessions: sessions,
    );

    await tester.scrollUntilVisible(
      find.text('Add Goal'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Add Goal'));
    await tester.pumpAndSettle();

    expect(find.text('New Goal'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Title (optional)'),
      'Custom squat goal',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Target reps'),
      '25',
    );
    await tester.tap(find.text('Save Goal'));
    await tester.pumpAndSettle();

    expect(find.text('New Goal'), findsNothing);
    expect(goals.activeGoals, isNotEmpty);
    expect(goals.focusGoal?.title, 'Custom squat goal');
    expect(goals.focusGoal?.targetReps, 25);
    expect(find.text('Goal added'), findsOneWidget);
  });

  testWidgets('Suggested Add creates a focused goal', (tester) async {
    final repo = InMemoryRepository();
    await repo.upsertProfile(const Profile(id: 'u1'));
    final goals = GoalsService(repo, focusStore: MemoryFocusGoalStore());
    final gamification = GamificationService(repo);
    final sessions = SessionService(repo);
    await sessions.saveSet(
      WorkoutSession(
        exercise: ExerciseType.squat,
        reps: 12,
        goodReps: 11,
        formScore: 80,
        startedAt: DateTime.now().subtract(const Duration(minutes: 1)),
        endedAt: DateTime.now(),
      ),
    );
    await gamification.load();

    await _pumpGoals(
      tester,
      goals: goals,
      gamification: gamification,
      sessions: sessions,
    );

    final addButton = find.widgetWithText(TextButton, 'Add');
    await tester.scrollUntilVisible(
      addButton.first,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(addButton.first);
    await tester.pumpAndSettle();
    expect(find.text('Suggested'), findsOneWidget);

    final before = goals.activeGoals.length;
    await tester.tap(addButton.first);
    await tester.pumpAndSettle();

    expect(goals.activeGoals.length, before + 1);
    expect(goals.focusGoal, isNotNull);
    expect(find.text('Goal added'), findsOneWidget);
  });
}
