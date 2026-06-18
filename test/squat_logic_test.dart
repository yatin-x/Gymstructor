import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/logic/rep_counter.dart';
import 'package:squat_rep_counter_app/ml/angle_calculator.dart';

void main() {
  test('computeAngle matches straight and right angle expectations', () {
    const calculator = AngleCalculator();

    expect(
      calculator.computeAngle(0, 0, 1, 0, 2, 0),
      closeTo(180.0, 0.0001),
    );
    expect(
      calculator.computeAngle(1, 0, 0, 0, 0, 1),
      closeTo(90.0, 0.0001),
    );
  });

  test('rep counter increments only after bottom then up', () {
    final counter = RepCounter(bottomKneeAngle: 126);

    counter.update('squats_up', 170);
    expect(counter.reps, 0);

    counter.update('squats_down', 120);
    expect(counter.bottomReached, isTrue);
    expect(counter.reps, 0);

    counter.update('squats_down', 100);
    expect(counter.reps, 0);

    counter.update('squats_up', 165);
    expect(counter.reps, 1);
    expect(counter.bottomReached, isFalse);
  });
}
