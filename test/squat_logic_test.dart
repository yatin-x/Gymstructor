import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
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
    final counter = RepCounter(
      exercise: ExerciseType.squat,
      bottomAngle: 126,
    );
    const top = PoseFeatures(
      leftKneeAngle: 170,
      rightKneeAngle: 170,
      leftHipAngle: 170,
      rightHipAngle: 170,
      leftElbowAngle: 170,
      rightElbowAngle: 170,
      leftShoulderAngle: 90,
      rightShoulderAngle: 90,
      spineAngle: 5,
      avgKneeAngle: 170,
      kneeSymmetry: 0,
      avgHipAngle: 170,
      hipSymmetry: 0,
      avgElbowAngle: 170,
      elbowSymmetry: 0,
      landmarkValues: {},
    );
    const bottom = PoseFeatures(
      leftKneeAngle: 120,
      rightKneeAngle: 120,
      leftHipAngle: 85,
      rightHipAngle: 85,
      leftElbowAngle: 170,
      rightElbowAngle: 170,
      leftShoulderAngle: 90,
      rightShoulderAngle: 90,
      spineAngle: 20,
      avgKneeAngle: 120,
      kneeSymmetry: 0,
      avgHipAngle: 85,
      hipSymmetry: 0,
      avgElbowAngle: 170,
      elbowSymmetry: 0,
      landmarkValues: {},
    );

    counter.update('squats_up', top);
    expect(counter.reps, 0);

    counter.update('squats_down', bottom);
    expect(counter.bottomReached, isTrue);
    expect(counter.reps, 0);

    counter.update('squats_down', bottom);
    expect(counter.reps, 0);

    counter.update('squats_up', top);
    expect(counter.reps, 1);
    expect(counter.bottomReached, isFalse);
  });
}
