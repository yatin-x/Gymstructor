import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:squat_rep_counter_app/data/in_memory_repository.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/screens/records_screen.dart';
import 'package:squat_rep_counter_app/screens/session_detail_screen.dart';
import 'package:squat_rep_counter_app/services/session_service.dart';

WorkoutSession makeSet({
  required ExerciseType exercise,
  int reps = 10,
}) =>
    WorkoutSession(
      exercise: exercise,
      reps: reps,
      goodReps: reps - 1,
      formScore: 88,
      durationSeconds: 45,
      pointsEarned: 40,
      startedAt: DateTime.now().subtract(const Duration(minutes: 3)),
      endedAt: DateTime.now(),
    );

Future<SessionService> _seededService() async {
  final repo = InMemoryRepository();
  final service = SessionService(repo);
  await service.saveSet(makeSet(exercise: ExerciseType.squat, reps: 12));
  await service.saveSet(makeSet(exercise: ExerciseType.pushup, reps: 8));
  return service;
}

void main() {
  testWidgets('Records filter narrows personal bests by exercise',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = await _seededService();
    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider.value(value: service)],
        child: const MaterialApp(home: RecordsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('This week'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('SQ'), findsWidgets);
    expect(find.text('PU'), findsWidgets);

    await tester.tap(find.text('Push-up').first);
    await tester.pumpAndSettle();

    expect(find.text('SQ'), findsNothing);
    expect(find.text('PU'), findsWidgets);
    expect(find.text('DL'), findsNothing);
  });

  testWidgets('SessionDetailScreen shows metrics and can delete',
      (tester) async {
    final service = await _seededService();
    final session = service.bestSessionFor(ExerciseType.pushup)!;

    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider.value(value: service)],
        child: MaterialApp(home: SessionDetailScreen(session: session)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Good'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('Delete set'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Delete set'), findsOneWidget);

    await tester.tap(find.text('Delete set'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(service.recent.any((s) => s.exercise == ExerciseType.pushup), isFalse);
    expect(service.bestReps[ExerciseType.pushup], isNull);
  });
}
