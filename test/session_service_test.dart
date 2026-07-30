import 'package:flutter_test/flutter_test.dart';
import 'package:squat_rep_counter_app/data/in_memory_repository.dart';
import 'package:squat_rep_counter_app/data/models.dart';
import 'package:squat_rep_counter_app/logic/exercise_type.dart';
import 'package:squat_rep_counter_app/services/session_service.dart';

WorkoutSession makeSet({
  ExerciseType exercise = ExerciseType.squat,
  int reps = 12,
  double formScore = 80,
}) =>
    WorkoutSession(
      exercise: exercise,
      reps: reps,
      goodReps: reps - 1,
      formScore: formScore,
      startedAt: DateTime.now().subtract(const Duration(minutes: 2)),
      endedAt: DateTime.now(),
    );

void main() {
  group('SessionService', () {
    test('saveSet then deleteSession removes row and updates bestReps',
        () async {
      final repo = InMemoryRepository();
      final service = SessionService(repo);

      final lowId = await service.saveSet(makeSet(reps: 8));
      final highId = await service.saveSet(makeSet(reps: 15));
      expect(lowId, isNotNull);
      expect(highId, isNotNull);
      expect(service.bestReps[ExerciseType.squat], 15);
      expect(service.recent.length, 2);

      final ok = await service.deleteSession(highId!);
      expect(ok, isTrue);
      expect(service.recent.length, 1);
      expect(service.recent.single.id, lowId);
      expect(service.bestReps[ExerciseType.squat], 8);
    });

    test('bestSessionFor returns highest-rep session for exercise', () async {
      final repo = InMemoryRepository();
      final service = SessionService(repo);

      await service.saveSet(makeSet(reps: 10));
      await service.saveSet(
        makeSet(exercise: ExerciseType.pushup, reps: 20),
      );
      await service.saveSet(makeSet(reps: 14));

      final best = service.bestSessionFor(ExerciseType.squat);
      expect(best?.reps, 14);
      expect(service.bestSessionFor(ExerciseType.deadlift), isNull);
    });

    test('refresh loads up to recentLimit sessions', () async {
      final repo = InMemoryRepository();
      final service = SessionService(repo);
      for (var i = 0; i < 3; i++) {
        await repo.insertSession(makeSet(reps: i + 1));
      }
      await service.refresh();
      expect(service.recent.length, 3);
      expect(service.bestReps[ExerciseType.squat], 3);
    });
  });
}
