import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/domain/progression.dart';
import 'package:gym_tracker/features/history/data/history_repository.dart';
import 'package:gym_tracker/features/routines/data/routine_models.dart';
import 'package:gym_tracker/features/routines/data/routine_repository.dart';
import 'package:gym_tracker/features/workout/data/workout_repository.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_env.dart';

void main() {
  late AppDatabase db;
  late TestClock clock;
  late SequentialIds ids;
  late Fixtures fx;
  late WorkoutRepository workout;
  late RoutineRepository routines;
  late HistoryRepository history;
  late String bench;
  late String squat;

  setUp(() async {
    db = newTestDatabase();
    clock = TestClock(DateTime(2026, 12, 3, 18));
    ids = SequentialIds();
    fx = Fixtures(db, ids);
    workout = WorkoutRepository(
      database: db,
      clock: clock.call,
      idGenerator: ids.call,
    );
    routines = RoutineRepository(
      database: db,
      clock: clock.call,
      idGenerator: ids.call,
    );
    history = HistoryRepository(database: db, clock: clock.call);
    bench = await fx.exercise('Press de banca');
    squat = await fx.exercise('Sentadilla');
  });

  tearDown(() => db.close());

  Future<String> pushRoutine() => routines.createRoutine(
        name: 'Empuje',
        exercises: [
          RoutineExerciseDraft(
            exerciseId: bench,
            exerciseName: 'Press de banca',
            targetSets: 3,
            targetRepsMin: 8,
            targetRepsMax: 12,
          ),
          RoutineExerciseDraft(
            exerciseId: squat,
            exerciseName: 'Sentadilla',
            targetSets: 2,
            targetRepsMin: 5,
            targetRepsMax: 5,
          ),
        ],
      );

  group('startSessionFromRoutine', () {
    test('sin historial: targetSets borradores a 0 kg y targetRepsMin reps',
        () async {
      final session = await workout.startSessionFromRoutine(await pushRoutine());
      expect(session.endedAt, isNull);
      expect(session.routineDayId, isNotNull);

      final logged = await fx.liveLogged(session.id);
      expect(logged.map((l) => l.exerciseId), [bench, squat]);

      final benchSets = await fx.liveSets(logged[0].id);
      expect(benchSets.map((s) => s.setNumber), [1, 2, 3]);
      for (final s in benchSets) {
        expect(s.isCompleted, isFalse);
        expect(s.completedAt, isNull);
        expect(s.isWarmup, isFalse);
        expect(s.weightKg, 0);
        expect(s.reps, 8);
      }
      final squatSets = await fx.liveSets(logged[1].id);
      expect(squatSets.map((s) => (s.weightKg, s.reps)), [(0.0, 5), (0.0, 5)]);
      expect(await workout.countIncompleteSets(session.id), 5);
    });

    test('precarga desde la i-ésima serie de trabajo de la última vez (o la '
        'última), con +1 rep de la doble progresión', () async {
      // Más antigua: no debe usarse.
      await fx.workout(DateTime(2026, 11, 20, 18), bench, [
        [50, 10],
        [50, 10],
        [50, 10],
      ]);
      // La última terminada: calentamiento + 2 de trabajo + un borrador viejo.
      final last = await fx.workout(
        DateTime(2026, 11, 27, 18),
        bench,
        [
          [60, 8],
          [62.5, 6],
        ],
        warmups: [
          [40, 10],
        ],
      );
      await fx.set(last.logged, 4, 90, 1, completed: false);
      // Más reciente pero borrada: se ignora.
      await fx.workout(DateTime(2026, 12, 1, 18), bench, [
        [200, 1],
      ], deleted: true);

      final session = await workout.startSessionFromRoutine(await pushRoutine());
      final logged = await fx.liveLogged(session.id);
      final benchSets = await fx.liveSets(logged[0].id);
      // Rango 8–12 sin llegar al tope: mismo peso y una rep más.
      expect(
        benchSets.map((s) => (s.setNumber, s.weightKg, s.reps, s.isWarmup)),
        [(1, 60.0, 9, false), (2, 62.5, 7, false), (3, 62.5, 7, false)],
      );
      expect(benchSets.every((s) => !s.isCompleted && s.completedAt == null),
          isTrue);
      // La sentadilla no tiene historial: 0 kg × targetRepsMin.
      final squatSets = await fx.liveSets(logged[1].id);
      expect(squatSets.map((s) => (s.weightKg, s.reps)), [(0.0, 5), (0.0, 5)]);
    });
  });

  group('doble progresión al empezar la rutina', () {
    Future<void> lastBench(List<int> reps, {double? lastRpe}) async {
      final s = await fx.session(DateTime(2026, 11, 27, 18));
      final l = await fx.logged(s, bench);
      for (var i = 0; i < reps.length; i++) {
        await fx.set(l, i + 1, 60, reps[i],
            rpe: i == reps.length - 1 ? lastRpe : null);
      }
    }

    Future<List<(double, int)>> benchDrafts({IncrementResolver? inc}) async {
      final session = await workout.startSessionFromRoutine(
        await pushRoutine(),
        incrementKgFor: inc,
      );
      final logged = await fx.liveLogged(session.id);
      return [
        for (final s in await fx.liveSets(logged[0].id)) (s.weightKg, s.reps),
      ];
    }

    test('todas al tope del rango: sube 2,5 kg y vuelve al mínimo', () async {
      await lastBench([12, 12, 12]);
      expect(await benchDrafts(), [(62.5, 8), (62.5, 8), (62.5, 8)]);
    });

    test('la última serie al fallo frena la subida', () async {
      await lastBench([12, 12, 12], lastRpe: 10);
      expect(await benchDrafts(), [(60.0, 12), (60.0, 12), (60.0, 12)]);
    });

    test('el salto lo decide quien llama (ajustes)', () async {
      await lastBench([12, 12, 12]);
      expect(await benchDrafts(inc: (_) => 5),
          [(65.0, 8), (65.0, 8), (65.0, 8)]);
    });

    test('suggestionFor coincide con lo precargado', () async {
      await lastBench([12, 11, 10], lastRpe: 7);
      final session = await workout.startSessionFromRoutine(await pushRoutine());
      final re = await workout.routineExerciseInSession(session.id, bench);
      final s = await workout.suggestionFor(re!, excludingSessionId: session.id);
      expect(s!.advice, ProgressionAdvice.increaseByReserve);
      final logged = await fx.liveLogged(session.id);
      final drafts = await fx.liveSets(logged[0].id);
      expect([for (final d in drafts) (d.weightKg, d.reps)], [
        for (var i = 0; i < 3; i++) (s.targetFor(i).weightKg, s.targetFor(i).reps),
      ]);
    });

    test('quitar y volver a añadir un ejercicio de la rutina recupera el '
        'objetivo y las series de la rutina', () async {
      await lastBench([12, 12]);
      final session = await workout.startSessionFromRoutine(await pushRoutine());
      final first = (await fx.liveLogged(session.id))[0];
      await workout.removeLoggedExercise(first.id);
      final again = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      final sets = await fx.liveSets(again.id);
      expect([for (final s in sets) (s.weightKg, s.reps, s.isCompleted)],
          [(62.5, 8, false), (62.5, 8, false), (62.5, 8, false)]);
    });

    test('fuera de una rutina no hay objetivo', () async {
      await lastBench([12, 12]);
      final session = await workout.startSession();
      expect(await workout.routineExerciseInSession(session.id, bench), isNull);
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      // Replica la última vez tal cual.
      expect(
          [for (final s in await fx.liveSets(logged.id)) (s.weightKg, s.reps)],
          [(60.0, 12), (60.0, 12)]);
    });
  });

  test('updateSetRpe guarda y borra el esfuerzo de la serie', () async {
    final session = await workout.startSession();
    final logged = await workout.addLoggedExercise(
      sessionId: session.id,
      exerciseId: squat,
    );
    final set = (await fx.liveSets(logged.id)).single;
    await workout.updateSetRpe(set.id, rpeFromRir(2));
    expect((await fx.liveSets(logged.id)).single.rpe, 8);
    await workout.updateSetRpe(set.id, null);
    expect((await fx.liveSets(logged.id)).single.rpe, isNull);
  });

  group('ciclo de vida de las series borrador', () {
    test('marcar, editar, añadir y terminar: limpia borradores y renumera',
        () async {
      await fx.workout(DateTime(2026, 11, 27, 18), bench, [
        [60, 8],
        [60, 8],
        [60, 8],
      ]);
      final session = await workout.startSessionFromRoutine(await pushRoutine());
      final logged = await fx.liveLogged(session.id);
      final benchLogged = logged[0].id;
      final squatLogged = logged[1].id;
      var benchSets = await fx.liveSets(benchLogged);

      clock.advance(const Duration(minutes: 5));
      await workout.updateSetFields(benchSets[0].id,
          weightKg: 65, isCompleted: true);
      await workout.updateSetFields(benchSets[1].id, reps: 7);
      final warmup = await workout.addSet(
        loggedExerciseId: benchLogged,
        weightKg: 30,
        reps: 10,
        isWarmup: true,
      );
      final draft = await workout.addSet(
        loggedExerciseId: benchLogged,
        weightKg: 70,
        reps: 3,
        isCompleted: false,
      );
      expect(warmup.setNumber, 4);
      expect(warmup.isCompleted, isTrue);
      expect(warmup.completedAt, isNotNull);
      expect(draft.setNumber, 5);
      expect(draft.isCompleted, isFalse);
      expect(draft.completedAt, isNull);

      benchSets = await fx.liveSets(benchLogged);
      expect(benchSets[0].isCompleted, isTrue);
      expect(benchSets[0].completedAt, clock.now);
      expect(benchSets[0].weightKg, 65);
      expect(benchSets[0].reps, 9); // no se tocó (8 + 1 de objetivo)
      expect(benchSets[1].reps, 7);
      expect(benchSets[1].weightKg, 60); // no se tocó
      expect(benchSets[1].isCompleted, isFalse);

      // 3 borradores en press + 2 en sentadilla.
      expect(await workout.countIncompleteSets(session.id), 5);
      final live = await workout.watchSessionLiveStats(session.id).first;
      expect(live.completedSets, 2); // la de trabajo + el calentamiento
      expect(live.volumeKg, 65 * 9); // sin calentamiento ni borradores
      expect(live.exerciseCount, 2);
      expect(live.totalSets, 7);
      expect(live.incompleteSets, 5);

      clock.advance(const Duration(minutes: 40));
      final result = await workout.endSession(session.id);
      expect(result, EndSessionResult.saved);

      final ended = await fx.sessionRow(session.id);
      expect(ended.endedAt, clock.now);
      expect(ended.deletedAt, isNull);
      // Solo quedan las completadas, renumeradas 1..n.
      final kept = await fx.liveSets(benchLogged);
      expect(
        kept.map((s) => (s.setNumber, s.weightKg, s.reps, s.isWarmup)),
        [(1, 65.0, 9, false), (2, 30.0, 10, true)],
      );
      // La sentadilla se quedó sin series completadas: fuera.
      expect((await fx.liveLogged(session.id)).map((l) => l.id), [benchLogged]);
      expect(await fx.liveSets(squatLogged), isEmpty);
      expect(await workout.countIncompleteSets(session.id), 0);
      expect(await workout.getActiveSession(), isNull);

      final summaries = await history.watchSessionSummaries().first;
      final summary = summaries.firstWhere((s) => s.session.id == session.id);
      expect(summary.totalSets, 2);
      expect(summary.totalVolumeKg, 65 * 9);
      expect(summary.totalExercises, 1);
    });

    test('terminar sin ninguna serie completada → discardedEmpty', () async {
      final session = await workout.startSessionFromRoutine(await pushRoutine());
      expect(await workout.endSession(session.id),
          EndSessionResult.discardedEmpty);
      final row = await fx.sessionRow(session.id);
      expect(row.deletedAt, isNotNull);
      expect(await workout.getActiveSession(), isNull);
      expect(await fx.liveLogged(session.id), isEmpty);
      expect(await history.watchSessionSummaries().first, isEmpty);
      expect((await history.watchHistoryStats().first).totalSessions, 0);

      // Una sesión vacía (sin ejercicios) también se descarta.
      final empty = await workout.startSession();
      expect(await workout.endSession(empty.id),
          EndSessionResult.discardedEmpty);
      expect((await fx.sessionRow(empty.id)).deletedAt, isNotNull);
    });

    test('solo calentamientos completados también cuenta como guardada',
        () async {
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      final sets = await fx.liveSets(logged.id);
      await workout.updateSetFields(sets.single.id,
          weightKg: 20, reps: 10, isWarmup: true, isCompleted: true);
      expect(await workout.endSession(session.id), EndSessionResult.saved);
    });

    test('updateSetFields: marcar, re-marcar conserva la hora, desmarcar',
        () async {
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      final setId = (await fx.liveSets(logged.id)).single.id;
      final tickedAt = clock.now;
      await workout.updateSetFields(setId, isCompleted: true);
      clock.advance(const Duration(minutes: 3));
      await workout.updateSetFields(setId, weightKg: 80, isCompleted: true);
      var row = (await fx.liveSets(logged.id)).single;
      expect(row.isCompleted, isTrue);
      expect(row.completedAt, tickedAt);
      expect(row.weightKg, 80);
      expect(row.updatedAt, clock.now);

      await workout.updateSetFields(setId, isCompleted: false);
      row = (await fx.liveSets(logged.id)).single;
      expect(row.isCompleted, isFalse);
      expect(row.completedAt, isNull);
      expect(row.weightKg, 80);

      // Sin campos: no hace nada.
      clock.advance(const Duration(minutes: 1));
      await workout.updateSetFields(setId);
      expect((await fx.liveSets(logged.id)).single.updatedAt,
          isNot(clock.now));
    });

    test('el updateSet antiguo sigue funcionando', () async {
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      final setId = (await fx.liveSets(logged.id)).single.id;
      await workout.updateSet(
          setId: setId, weightKg: 50, reps: 5, rpe: 8, isWarmup: true);
      final row = (await fx.liveSets(logged.id)).single;
      expect((row.weightKg, row.reps, row.rpe, row.isWarmup),
          (50.0, 5, 8.0, true));
    });

    test('borrar una serie renumera las demás a 1..n', () async {
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      for (var i = 0; i < 3; i++) {
        await workout.addSet(
            loggedExerciseId: logged.id, weightKg: 60.0 + i, reps: 5);
      }
      var sets = await fx.liveSets(logged.id);
      expect(sets.map((s) => s.setNumber), [1, 2, 3, 4]);
      await workout.deleteSet(sets[1].id);
      sets = await fx.liveSets(logged.id);
      expect(sets.map((s) => (s.setNumber, s.weightKg)),
          [(1, 0.0), (2, 61.0), (3, 62.0)]);
      await workout.deleteSet(sets[0].id);
      sets = await fx.liveSets(logged.id);
      expect(sets.map((s) => (s.setNumber, s.weightKg)), [(1, 61.0), (2, 62.0)]);
      final next = await workout.addSet(
          loggedExerciseId: logged.id, weightKg: 63, reps: 5);
      expect(next.setNumber, 3);
    });

    test('watchSessionLiveStats emite al marcar series', () async {
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: bench,
      );
      final setId = (await fx.liveSets(logged.id)).single.id;
      final emissions = <SessionLiveStats>[];
      final sub = workout.watchSessionLiveStats(session.id).listen(emissions.add);
      await pumpEventQueue();
      expect(emissions.last,
          const SessionLiveStats(
              completedSets: 0, volumeKg: 0, exerciseCount: 1, totalSets: 1));
      await workout.updateSetFields(setId,
          weightKg: 100, reps: 5, isCompleted: true);
      await pumpEventQueue();
      expect(emissions.last,
          const SessionLiveStats(
              completedSets: 1, volumeKg: 500, exerciseCount: 1, totalSets: 1));
      await sub.cancel();
    });
  });

  group('addLoggedExercise', () {
    test('sin historial: una serie vacía (0 kg, 0 reps)', () async {
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: squat,
      );
      final sets = await fx.liveSets(logged.id);
      expect(sets.map((s) => (s.setNumber, s.weightKg, s.reps, s.isCompleted)),
          [(1, 0.0, 0, false)]);
    });

    test('replica las series de trabajo de la última vez (máx. 6)', () async {
      await fx.workout(
        DateTime(2026, 11, 30, 18),
        squat,
        [
          for (var i = 0; i < 8; i++) [100 + i * 2.5, 5],
        ],
        warmups: [
          [60, 5],
        ],
      );
      final session = await workout.startSession();
      final logged = await workout.addLoggedExercise(
        sessionId: session.id,
        exerciseId: squat,
      );
      final sets = await fx.liveSets(logged.id);
      expect(sets.length, WorkoutRepository.maxPrefilledSets);
      expect(sets.map((s) => s.weightKg),
          [100.0, 102.5, 105.0, 107.5, 110.0, 112.5]);
      expect(sets.every((s) => !s.isCompleted && !s.isWarmup), isTrue);
      expect(sets.map((s) => s.setNumber), [1, 2, 3, 4, 5, 6]);
    });

    test('se añade al final aunque se haya quitado un ejercicio', () async {
      final session = await workout.startSession();
      final a = await workout.addLoggedExercise(
          sessionId: session.id, exerciseId: bench);
      final b = await workout.addLoggedExercise(
          sessionId: session.id, exerciseId: squat);
      final c = await workout.addLoggedExercise(
          sessionId: session.id, exerciseId: bench);
      expect([a, b, c].map((l) => l.orderInSession), [0, 1, 2]);
      await workout.removeLoggedExercise(b.id);
      final d = await workout.addLoggedExercise(
          sessionId: session.id, exerciseId: squat);
      expect(d.orderInSession, 3);
    });
  });

  test('repeatSession copia las series COMPLETADAS como borradores', () async {
    final source = await fx.session(DateTime(2026, 11, 30, 18));
    final benchLogged = await fx.logged(source, bench, order: 0);
    await fx.set(benchLogged, 1, 40, 10, warmup: true);
    await fx.set(benchLogged, 2, 80, 5, rpe: 8);
    await fx.set(benchLogged, 3, 999, 1, deleted: true);
    await fx.set(benchLogged, 4, 85, 3);
    await fx.set(benchLogged, 5, 90, 1, completed: false);
    final squatLogged = await fx.logged(source, squat, order: 1);
    await fx.set(squatLogged, 1, 100, 5, completed: false);

    final copy = await workout.repeatSession(source);
    expect(copy.id, isNot(source));
    expect(copy.endedAt, isNull);
    final logged = await fx.liveLogged(copy.id);
    expect(logged.map((l) => l.exerciseId), [bench, squat]);
    final benchSets = await fx.liveSets(logged[0].id);
    expect(
      benchSets.map((s) =>
          (s.setNumber, s.weightKg, s.reps, s.isWarmup, s.isCompleted, s.rpe)),
      [
        (1, 40.0, 10, true, false, null),
        (2, 80.0, 5, false, false, null),
        (3, 85.0, 3, false, false, null),
      ],
    );
    // Sin series completadas en el original: una fila vacía.
    final squatSets = await fx.liveSets(logged[1].id);
    expect(squatSets.map((s) => (s.weightKg, s.reps, s.isCompleted)),
        [(0.0, 0, false)]);
    // El original no se toca.
    expect((await fx.liveSets(benchLogged)).length, 4);
  });

  test('la sesión activa con borradores no aparece en el historial', () async {
    await fx.workout(DateTime(2026, 11, 30, 18), bench, [
      [80, 5],
    ]);
    final session = await workout.startSessionFromRoutine(await pushRoutine());
    expect(await history.watchSessionSummaries().first, hasLength(1));
    final stats = await history.watchHistoryStats().first;
    expect(stats.totalSessions, 1);
    expect(stats.totalSets, 1);
    // Los borradores tampoco cuentan para "la última vez".
    final previous = await history.getPreviousExerciseSets(exerciseId: bench);
    expect(previous!.sets.map((s) => s.weightKg), [80.0]);
    expect(session.endedAt, isNull);
  });
}
