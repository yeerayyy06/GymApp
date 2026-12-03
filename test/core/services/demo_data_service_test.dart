import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/database/seed.dart';
import 'package:gym_tracker/core/services/demo_data_service.dart';
import 'package:gym_tracker/features/workout/data/workout_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_env.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  late TestClock clock;
  late SequentialIds ids;
  late DemoDataService demo;

  setUp(() async {
    db = newTestDatabase();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = TestClock(DateTime(2026, 12, 3, 18));
    ids = SequentialIds();
    await seedExercisesIfEmpty(db: db, now: clock.call, idGenerator: ids.call);
    demo = DemoDataService(
      db: db,
      clock: clock.call,
      idGenerator: ids.call,
      prefs: prefs,
    );
  });

  tearDown(() => db.close());

  test('quitar los datos de prueba no toca los reales', () async {
    final fx = Fixtures(db, ids);
    final squat = (await db.select(db.exercises).get())
        .firstWhere((e) => e.name == 'Sentadilla')
        .id;
    // Datos reales previos.
    final real = await fx.workout(DateTime(2026, 11, 2, 18), squat, [
      [100, 5],
    ]);
    expect(await demo.hasDemoData(), isFalse);

    final emitted = <bool>[];
    final sub = demo.watchHasDemoData().listen(emitted.add);

    final result = await demo.generate(days: 90);
    expect(result.sessions, greaterThan(40));
    expect(result.routines, 3);
    expect(await demo.hasDemoData(), isTrue);
    expect(prefs.getString(DemoDataService.idsKey), isNotNull);
    // Generadas a medianoche correcta pese al cambio de hora de octubre.
    final sessions = await db.select(db.workoutSessions).get();
    expect(
      sessions.every((s) => s.startedAt.hour >= 17 && s.startedAt.hour <= 19),
      isTrue,
    );

    // Una sesión REAL empezada desde una rutina de prueba.
    final workout = WorkoutRepository(
      database: db,
      clock: clock.call,
      idGenerator: ids.call,
    );
    final demoRoutine = (await db.select(db.routines).get()).first;
    final fromDemo = await workout.startSessionFromRoutine(demoRoutine.id);
    expect(fromDemo.routineDayId, isNotNull);

    final removed = await demo.removeDemoData();
    expect(removed.sessions, result.sessions);
    expect(removed.routines, result.routines);
    expect(removed.bodyweightEntries, result.bodyweightEntries);
    expect(await demo.hasDemoData(), isFalse);
    expect(prefs.getString(DemoDataService.idsKey), isNull);

    final left = await db.select(db.workoutSessions).get();
    expect(left.map((s) => s.id).toSet(), {real.session, fromDemo.id});
    expect(left.firstWhere((s) => s.id == fromDemo.id).routineDayId, isNull);
    expect(await db.select(db.routines).get(), isEmpty);
    expect(await db.select(db.bodyweightEntries).get(), isEmpty);
    // Las series reales siguen ahí; las de prueba no.
    final sets = await db.select(db.loggedSets).get();
    expect(sets.map((s) => s.id), containsAll(real.sets));
    final realLogged = await db.select(db.loggedExercises).get();
    expect(realLogged.map((l) => l.sessionId).toSet(),
        {real.session, fromDemo.id});
    expect(await db.select(db.exercises).get(), hasLength(12));

    await pumpEventQueue();
    await sub.cancel();
    expect(emitted.first, isFalse);
    expect(emitted, contains(true));
    expect(emitted.last, isFalse);
  });

  test('sin preferencias registradas no borra nada', () async {
    final noPrefs = DemoDataService(
      db: db,
      clock: clock.call,
      idGenerator: ids.call,
    );
    await noPrefs.generate(days: 14);
    final removed = await noPrefs.removeDemoData();
    expect(removed.sessions, 0);
    expect(await db.select(db.workoutSessions).get(), isNotEmpty);
  });
}
