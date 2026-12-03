import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/domain/muscle_group.dart';
import 'package:gym_tracker/core/domain/pr.dart';
import 'package:gym_tracker/features/history/data/history_repository.dart';
import 'package:gym_tracker/features/workout/data/workout_repository.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_env.dart';

void main() {
  late AppDatabase db;
  late TestClock clock;
  late SequentialIds ids;
  late Fixtures fx;
  late HistoryRepository history;
  late WorkoutRepository workout;
  late String bench;

  setUp(() async {
    db = newTestDatabase();
    clock = TestClock(DateTime(2026, 12, 3, 18));
    ids = SequentialIds();
    fx = Fixtures(db, ids);
    history = HistoryRepository(database: db, clock: clock.call);
    workout = WorkoutRepository(
      database: db,
      clock: clock.call,
      idGenerator: ids.call,
    );
    bench = await fx.exercise('Press de banca', primary: [MuscleGroup.chest]);
  });

  tearDown(() => db.close());

  group('solo cuentan las series completadas', () {
    late String sessionId;
    late String loggedId;

    setUp(() async {
      sessionId = await fx.session(DateTime(2026, 12, 2, 18));
      loggedId = await fx.logged(sessionId, bench);
      await fx.set(loggedId, 1, 40, 10, warmup: true);
      await fx.set(loggedId, 2, 100, 5);
      await fx.set(loggedId, 3, 200, 5, completed: false); // borrador
      await fx.set(loggedId, 4, 300, 5, deleted: true);
    });

    test('resúmenes, estadísticas y detalle', () async {
      final summary = (await history.watchSessionSummaries().first).single;
      expect(summary.totalSets, 2); // calentamiento + trabajo
      expect(summary.totalVolumeKg, 500); // el calentamiento no suma volumen
      final stats = await history.watchHistoryStats().first;
      expect(stats.totalSets, 2);
      expect(stats.totalVolumeKg, 500);
      final detail = (await history.watchSessionDetail(sessionId).first)!;
      expect(detail.totalSets, 2);
      expect(detail.totalVolumeKg, 500);
      expect(detail.exercises.single.sets.map((s) => s.weightKg), [40.0, 100.0]);
    });

    test('historial por ejercicio, mejores marcas, músculos y "cerca del PR"',
        () async {
      final exHistory = (await history.watchExerciseHistory(bench).first)!;
      expect(exHistory.totalSets, 2);
      expect(exHistory.prs!.bestWeightKg, 100);
      final allTime = await history.watchAllTimePRs().first;
      expect(allTime[bench]!.bestWeightKg, 100);
      final volume = await history.watchVolumeByMuscleGroup().first;
      expect(volume[MuscleGroup.chest], 500);
      // 100 es la mejor y la reciente: no está "cerca", ya es el PR.
      expect(await history.watchExercisesNearPR().first, isEmpty);
    });

    test('la sesión anterior devuelve solo series completadas', () async {
      final previous = await history.getPreviousExerciseSets(exerciseId: bench);
      expect(previous!.sets.map((s) => (s.weightKg, s.isWarmup)),
          [(40.0, true), (100.0, false)]);
      expect(previous.sessionStartedAt, DateTime(2026, 12, 2, 18));
      expect(
        await history.getPreviousExerciseSets(
          exerciseId: bench,
          excludingSessionId: sessionId,
        ),
        isNull,
      );
    });
  });

  group('récords', () {
    test('primera sesión sin PR; solo la serie que bate la marca la tiene',
        () async {
      final first = await fx.workout(DateTime(2026, 11, 1, 18), bench, [
        [80, 5],
        [90, 5],
      ]);
      // Sesión con tres series a 100 kg: solo la primera es PR de peso.
      final second = await fx.workout(DateTime(2026, 11, 8, 18), bench, [
        [100, 5],
        [100, 5],
        [100, 5],
      ], warmups: [
        [120, 1], // calentamiento pesado: no cuenta
      ]);
      final events = await history.watchPrEvents().first;
      for (final id in first.sets) {
        expect(events.containsKey(id), isFalse);
      }
      expect(events[second.sets[1]], {PrKind.weight, PrKind.oneRm});
      expect(events.containsKey(second.sets[0]), isFalse); // calentamiento
      expect(events.containsKey(second.sets[2]), isFalse);
      expect(events.containsKey(second.sets[3]), isFalse);

      final recent = await history.watchRecentPRs().first;
      expect(recent, hasLength(1));
      expect(recent.single.setId, second.sets[1]);
      expect(recent.single.sessionId, second.session);
      expect(recent.single.isWeightPR, isTrue);
      expect(recent.single.is1RMPR, isTrue);
      expect(recent.single.weightKg, 100);
    });

    test('prKindsForSet tras marcar una serie en la sesión activa', () async {
      await fx.workout(DateTime(2026, 11, 1, 18), bench, [
        [100, 5],
      ]);
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      final draft = (await fx.liveSets(logged.id)).single;
      expect(draft.weightKg, 100); // precargada desde la última vez
      // Sin completar no es récord.
      await workout.updateSetFields(draft.id, weightKg: 105);
      expect(await history.prKindsForSet(draft.id), isEmpty);
      await workout.updateSetFields(draft.id, isCompleted: true);
      expect(await history.prKindsForSet(draft.id),
          {PrKind.weight, PrKind.oneRm});
      // Igualarla después en la misma sesión ya no es récord.
      final again = await workout.addSet(
          loggedExerciseId: logged.id, weightKg: 105, reps: 5);
      expect(await history.prKindsForSet(again.id), isEmpty);
      // Más reps con el mismo peso: récord de 1RM, no de peso.
      final moreReps = await workout.addSet(
          loggedExerciseId: logged.id, weightKg: 105, reps: 8);
      expect(await history.prKindsForSet(moreReps.id), {PrKind.oneRm});
      expect(await history.prKindsForSet('no-existe'), isEmpty);
      // Los PR de la sesión activa no salen en "récords recientes".
      expect(await history.watchRecentPRs().first, isEmpty);
    });

    test('en la primera sesión de un ejercicio no hay celebración', () async {
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      final setId = (await fx.liveSets(logged.id)).single.id;
      await workout.updateSetFields(setId,
          weightKg: 60, reps: 10, isCompleted: true);
      expect(await history.prKindsForSet(setId), isEmpty);
    });
  });
}
