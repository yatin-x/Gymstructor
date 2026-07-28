import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:squat_rep_counter_app/data/in_memory_repository.dart';
import 'package:squat_rep_counter_app/screens/home_screen.dart';
import 'package:squat_rep_counter_app/services/gamification_service.dart';
import 'package:squat_rep_counter_app/services/goals_service.dart';
import 'package:squat_rep_counter_app/services/session_service.dart';

Widget _wrap(Widget child) {
  final repo = InMemoryRepository();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => SessionService(repo)),
      ChangeNotifierProvider(create: (_) => GamificationService(repo)),
      ChangeNotifierProvider(create: (_) => GoalsService(repo)),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('home shell renders and switches prototype tabs on phone layout',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(const HomeScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Form Coach'), findsOneWidget);
    expect(find.text('Start a live set'), findsOneWidget);

    await tester.tap(find.text('Records'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Highest reps by exercise'), findsOneWidget);

    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Movement quality and form metrics'), findsOneWidget);

    await tester.tap(find.text('Goals'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Planned progress targets'), findsOneWidget);
    // Add Goal flow is available on the real Goals tab.
    expect(find.text('Add Goal'), findsOneWidget);
  });
}
