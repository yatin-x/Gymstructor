import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:squat_rep_counter_app/data/in_memory_repository.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/screens/records_screen.dart';
import 'package:squat_rep_counter_app/services/session_service.dart';

void main() {
  testWidgets('Insights shows overview and recent sets when data exists',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = InMemoryRepository();
    final service = SessionService(repo);
    await service.saveSet(
      WorkoutSession(
        exercise: ExerciseType.squat,
        reps: 10,
        goodReps: 9,
        formScore: 86,
        avgPrimaryAngle: 92,
        depthVariance: 4,
        avgTempoSeconds: 2.1,
        avgSymmetry: 5,
        startedAt: DateTime.now().subtract(const Duration(minutes: 2)),
        endedAt: DateTime.now(),
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider.value(value: service)],
        child: const MaterialApp(home: FormInsightsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Overall form'), findsOneWidget);
    expect(find.text('Depth consistency'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Recent sets'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Recent sets'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('SQ'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('SQ'), findsOneWidget);
  });
}
