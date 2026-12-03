import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/database/seed.dart';
import 'package:gym_tracker/core/domain/muscle_group.dart';
import 'package:gym_tracker/core/services/backup_service.dart';
import 'package:gym_tracker/features/routines/data/routine_models.dart';
import 'package:gym_tracker/features/routines/data/routine_repository.dart';
import 'package:gym_tracker/features/workout/data/workout_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_env.dart';

const _initialPrefs = <String, Object>{
  'settings.weightUnit': 'lbs',
  'settings.defaultRestSeconds': 120,
  'settings.hasCompletedOnboarding': true,
  'settings.accentColor': 'green',
  'health.water.2026-12-01': 6,
  'health.sleep.2026-12-01': '450:4',
  'health.energy.2026-12-02': 3,
  'health.goal.waterGlasses': 10,
  'backup.lastExportAt': '2026-11-01T10:00:00.000Z',
  'other.unrelated': 'no se toca',
};

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  late TestClock clock;
  late SequentialIds ids;
  late Fixtures fx;
  late BackupService backup;
  late int prefsReplaced;

  /// Datos variados: catálogo, ejercicio propio, ejercicio borrado pero
  /// usado, rutina viva, rutina borrada pero usada por una sesión, sesión
  /// borrada, ejercicio registrado borrado, serie borrada, sesión activa con
  /// borradores, pesos (uno borrado) y textos con caracteres especiales.
  Future<void> populate() async {
    await seedExercisesIfEmpty(db: db, now: clock.call, idGenerator: ids.call);
    final catalog = await db.select(db.exercises).get();
    final squatId = catalog.firstWhere((e) => e.name == 'Sentadilla').id;
    await prefs.setInt('settings.restForExercise.$squatId', 150);

    final curl = ids();
    await db.into(db.exercises).insert(
          ExercisesCompanion.insert(
            id: curl,
            name: 'Curl martillo "neutro", 1×',
            primaryMuscles: const [MuscleGroup.biceps],
            secondaryMuscles: const Value([MuscleGroup.forearms]),
            equipment: const Value('Mancuernas'),
            source: catalog.first.source,
            sourceId: const Value('custom-1'),
            isCompound: const Value(true),
            createdAt: DateTime(2026, 2, 3, 4, 5, 6),
            updatedAt: DateTime(2026, 2, 3, 4, 5, 7),
          ),
        );
    final oldExercise =
        await fx.exercise('Viejo', deletedAt: DateTime(2026, 3, 1));
    await fx.exercise('Borrado sin uso', deletedAt: DateTime(2026, 3, 2));

    final routines = RoutineRepository(
      database: db,
      clock: clock.call,
      idGenerator: ids.call,
    );
    await routines.createRoutine(
      name: 'Push',
      description: 'Pecho y\nhombro',
      exercises: [
        RoutineExerciseDraft(
            exerciseId: squatId, exerciseName: 'Sentadilla', notes: 'lento'),
        RoutineExerciseDraft(exerciseId: curl, exerciseName: 'Curl'),
      ],
    );
    final oldRoutine = await routines.createRoutine(
      name: 'Antigua',
      exercises: [
        RoutineExerciseDraft(exerciseId: squatId, exerciseName: 'Sentadilla'),
      ],
    );
    final oldDay = (await (db.select(db.routineDays)
              ..where((t) => t.routineId.equals(oldRoutine)))
            .getSingle())
        .id;
    final workout = WorkoutRepository(
      database: db,
      clock: clock.call,
      idGenerator: ids.call,
    );
    clock.set(DateTime(2026, 11, 20, 18, 30));
    final fromOld = await workout.startSessionFromRoutine(oldRoutine);
    final fromOldSets = await fx.liveSets((await fx.liveLogged(fromOld.id)).single.id);
    await workout.updateSetFields(fromOldSets.first.id,
        weightKg: 100, reps: 5, isCompleted: true);
    clock.set(DateTime(2026, 11, 20, 19, 30));
    await workout.endSession(fromOld.id);
    await routines.deleteRoutine(oldRoutine);
    expect(oldDay, isNotEmpty);

    final main = await fx.session(
      DateTime(2026, 11, 27, 18, 0, 15),
      notes: 'Buen día "pesado"\nñandú, 100% 💪',
    );
    final squatLogged = await fx.logged(main, squatId);
    await fx.set(squatLogged, 1, 60, 10, warmup: true);
    await fx.set(squatLogged, 2, 102.5, 5, rpe: 8.5, restSeconds: 90);
    await fx.set(squatLogged, 3, 0.1 + 0.2, 3); // doble "feo" a propósito
    await fx.set(squatLogged, 4, 999, 1, deleted: true);
    final oldLogged = await fx.logged(main, oldExercise, order: 1);
    await fx.set(oldLogged, 1, 20, 12);
    final removedLogged = await fx.logged(main, curl, order: 2, deleted: true);
    await fx.set(removedLogged, 1, 12, 12);

    final deletedSession =
        await fx.session(DateTime(2026, 11, 28, 18), deleted: true);
    final dl = await fx.logged(deletedSession, squatId);
    await fx.set(dl, 1, 500, 1);

    clock.set(DateTime(2026, 12, 3, 17, 45));
    final active = await workout.startSession();
    await workout.addLoggedExercise(sessionId: active.id, exerciseId: squatId);

    for (final (kg, day, deleted) in [
      (73.4, 1, false),
      (73.25, 2, false),
      (80.0, 3, true),
    ]) {
      final at = DateTime(2026, 12, day, 7, 30);
      await db.into(db.bodyweightEntries).insert(
            BodyweightEntriesCompanion.insert(
              id: ids(),
              weightKg: kg,
              measuredAt: at,
              createdAt: at,
              updatedAt: at,
              deletedAt: Value(deleted ? at : null),
            ),
          );
    }
    clock.set(DateTime(2026, 12, 3, 18, 0));
  }

  Map<String, Object?> managedPrefs(SharedPreferences p) => {
        for (final k in p.getKeys().toList()..sort())
          if (BackupService.preferencePrefixes.any(k.startsWith)) k: p.get(k),
      };

  setUp(() async {
    db = newTestDatabase();
    SharedPreferences.setMockInitialValues(Map.of(_initialPrefs));
    prefs = await SharedPreferences.getInstance();
    clock = TestClock(DateTime(2026, 1, 1, 9));
    ids = SequentialIds();
    fx = Fixtures(db, ids);
    prefsReplaced = 0;
    backup = BackupService(
      db: db,
      prefs: prefs,
      clock: clock.call,
      onPreferencesReplaced: () => prefsReplaced++,
    );
    await populate();
  });

  tearDown(() => db.close());

  test('exporta el formato esperado', () async {
    final json = await backup.exportJson();
    final root = jsonDecode(json) as Map<String, dynamic>;
    expect(root['format'], 'gym-tracker-backup');
    expect(root['version'], 1);
    expect(root['exportedAt'], '2026-12-03T${DateTime(2026, 12, 3, 18).toUtc().hour.toString().padLeft(2, '0')}:00:00.000Z');
    final data = root['data'] as Map<String, dynamic>;
    expect(data.keys, [
      'exercises',
      'routines',
      'routineDays',
      'routineExercises',
      'workoutSessions',
      'loggedExercises',
      'loggedSets',
      'bodyweightEntries',
    ]);
    List<Map<String, dynamic>> rows(String t) =>
        (data[t] as List).cast<Map<String, dynamic>>();
    final names = rows('exercises').map((e) => e['name']).toSet();
    expect(names, containsAll(['Sentadilla', 'Peso muerto', 'Viejo']));
    expect(names, isNot(contains('Borrado sin uso')));
    expect(rows('exercises'), hasLength(12 + 2)); // catálogo + curl + Viejo
    // La rutina borrada viaja como lápida porque una sesión la referencia,
    // pero sin sus ejercicios de rutina.
    final antigua = rows('routines').firstWhere((r) => r['name'] == 'Antigua');
    expect(antigua['deletedAt'], isNotNull);
    expect(rows('routineDays'), hasLength(2));
    expect(rows('routineExercises'), hasLength(2));
    expect(rows('workoutSessions'), hasLength(3)); // sin la sesión borrada
    expect(rows('loggedSets').map((s) => s['weightKg']),
        isNot(contains(999.0)));
    expect(rows('loggedSets').map((s) => s['weightKg']),
        isNot(contains(500.0)));
    expect(rows('bodyweightEntries'), hasLength(2));
    final prefsOut = root['preferences'] as Map<String, dynamic>;
    expect(prefsOut['settings.weightUnit'], 'lbs');
    expect(prefsOut['health.sleep.2026-12-01'], '450:4');
    expect(prefsOut.keys.where((k) => k.startsWith('settings.restForExercise.')),
        hasLength(1));
    expect(prefsOut.containsKey('backup.lastExportAt'), isFalse);
    expect(prefsOut.containsKey('other.unrelated'), isFalse);
  });

  test('ida y vuelta exacta: exportar → borrar/cambiar → importar → exportar',
      () async {
    final original = await backup.exportJson();
    final originalPrefs = managedPrefs(prefs);

    // Destrozamos el estado actual.
    await backup.clearAllData();
    expect(prefsReplaced, 1);
    await fx.exercise('Basura');
    await fx.session(DateTime(2026, 12, 3, 9));
    await prefs.setString('settings.weightUnit', 'kg');
    await prefs.setBool('settings.newThing', true);
    await prefs.setInt('health.water.2026-12-03', 2);
    expect(await backup.exportJson(), isNot(original));

    final preview = backup.previewJson(original);
    final summary = await backup.importJson(original);
    expect(prefsReplaced, 2);
    expect(summary.toString(), preview.toString());
    expect(summary.exercises, 14);
    expect(summary.routines, 2);
    expect(summary.routineDays, 2);
    expect(summary.routineExercises, 2);
    expect(summary.sessions, 3);
    expect(summary.bodyweightEntries, 2);
    expect(summary.exportedAt, DateTime(2026, 12, 3, 18));

    // Misma base de datos y mismas preferencias, byte a byte.
    expect(await backup.exportJson(), original);
    expect(managedPrefs(prefs), originalPrefs);
    expect(prefs.getString('other.unrelated'), 'no se toca');
    expect(prefs.getString('backup.lastExportAt'), '2026-11-01T10:00:00.000Z');

    // Los valores concretos sobreviven intactos.
    final notes = await (db.select(db.workoutSessions)
          ..where((t) => t.notes.isNotNull()))
        .getSingle();
    expect(notes.notes, 'Buen día "pesado"\nñandú, 100% 💪');
    expect(notes.startedAt, DateTime(2026, 11, 27, 18, 0, 15));
    final sets = await db.select(db.loggedSets).get();
    expect(sets.map((s) => s.weightKg), contains(0.1 + 0.2));
    expect(sets.firstWhere((s) => s.weightKg == 102.5).rpe, 8.5);
    expect(sets.firstWhere((s) => s.weightKg == 102.5).restSeconds, 90);
    final curl = await (db.select(db.exercises)
          ..where((t) => t.sourceId.equals('custom-1')))
        .getSingle();
    expect(curl.secondaryMuscles, [MuscleGroup.forearms]);
    expect(curl.isCompound, isTrue);
    // La sesión activa vuelve con sus borradores.
    final active = await WorkoutRepository(
      database: db,
      clock: clock.call,
      idGenerator: ids.call,
    ).getActiveSession();
    expect(active, isNotNull);
  });

  test('restaurar en un "dispositivo nuevo" deja exactamente lo mismo',
      () async {
    final original = await backup.exportJson();
    final originalPrefs = managedPrefs(prefs);

    final db2 = newTestDatabase();
    addTearDown(db2.close);
    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    final backup2 = BackupService(db: db2, prefs: prefs2, clock: clock.call);
    // Un dispositivo recién instalado ya tiene su propio catálogo sembrado.
    await seedExercisesIfEmpty(
        db: db2, now: clock.call, idGenerator: SequentialIds('otro').call);

    await backup2.importJson(original);
    expect(await backup2.exportJson(), original);
    expect(managedPrefs(prefs2), originalPrefs);
  });

  group('archivos no válidos: lanzan BackupFormatException y no tocan nada',
      () {
    late String original;
    late Map<String, dynamic> root;

    setUp(() async {
      original = await backup.exportJson();
      root = jsonDecode(original) as Map<String, dynamic>;
    });

    String mutate(void Function(Map<String, dynamic> root) change) {
      final copy = jsonDecode(original) as Map<String, dynamic>;
      change(copy);
      return jsonEncode(copy);
    }

    Map<String, dynamic> firstRow(Map<String, dynamic> r, String table) =>
        ((r['data'] as Map)[table] as List).first as Map<String, dynamic>;

    final cases = <String, (String Function(), String)>{};

    setUp(() {
      cases
        ..clear()
        ..addAll({
          'no es JSON': (() => 'esto no es json {', 'no es JSON'),
          'raíz que no es objeto': (() => '[1, 2]', 'no es una copia de seguridad de Gym Tracker'),
          'otro formato': (
            () => jsonEncode({'format': 'otra-app', 'version': 1}),
            'no es una copia de seguridad de Gym Tracker',
          ),
          'versión futura': (
            () => mutate((r) => r['version'] = 2),
            'versión más reciente',
          ),
          'versión no numérica': (
            () => mutate((r) => r['version'] = '1'),
            'versión de formato válida',
          ),
          'falta una tabla': (
            () => mutate((r) => (r['data'] as Map).remove('loggedSets')),
            'falta "loggedSets"',
          ),
          'tipo de campo erróneo': (
            () => mutate((r) => firstRow(r, 'loggedSets')['weightKg'] = 'pesado'),
            'datos no válidos en "loggedSets"',
          ),
          'fecha inválida': (
            () => mutate((r) => firstRow(r, 'workoutSessions')['startedAt'] = 'ayer'),
            'datos no válidos en "workoutSessions"',
          ),
          'grupo muscular desconocido': (
            () => mutate((r) => firstRow(r, 'exercises')['primaryMuscles'] = ['alas']),
            'datos no válidos en "exercises"',
          ),
          'referencia rota': (
            () => mutate((r) => firstRow(r, 'loggedSets')['loggedExerciseId'] = 'nope'),
            'apuntan a datos que no existen',
          ),
          'id duplicado': (
            () => mutate((r) {
              final list = (r['data'] as Map)['bodyweightEntries'] as List;
              list.add(Map<String, dynamic>.of(list.first as Map<String, dynamic>));
            }),
            'duplicados',
          ),
          'preferencia con tipo raro': (
            () => mutate((r) =>
                (r['preferences'] as Map)['settings.weightUnit'] = {'a': 1}),
            'preferencias no son válidas',
          ),
        });
    });

    test('todos los casos', () async {
      expect(root['format'], 'gym-tracker-backup');
      final prefsBefore = managedPrefs(prefs);
      for (final entry in cases.entries) {
        final (build, fragment) = entry.value;
        final input = build();
        await expectLater(
          backup.importJson(input),
          throwsA(
            isA<BackupFormatException>().having(
              (e) => e.message,
              'message',
              contains(fragment),
            ),
          ),
          reason: entry.key,
        );
        expect(() => backup.previewJson(input),
            throwsA(isA<BackupFormatException>()),
            reason: entry.key);
        expect(await backup.exportJson(), original, reason: entry.key);
        expect(managedPrefs(prefs), prefsBefore, reason: entry.key);
      }
      expect(prefsReplaced, 0);
    });

    test('un fallo a mitad de la transacción deshace todo', () async {
      final otherDevice = mutate((r) {
        ((r['preferences'] as Map))['settings.weightUnit'] = 'kg';
      });
      final prefsBefore = managedPrefs(prefs);
      // Fuerza un error al insertar la última tabla (ya borradas todas).
      await db.customStatement(
        'CREATE TRIGGER boom BEFORE INSERT ON bodyweight_entries '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(backup.importJson(otherDevice), throwsA(anything));
      await db.customStatement('DROP TRIGGER boom');
      expect(await backup.exportJson(), original);
      expect(managedPrefs(prefs), prefsBefore);
      expect(prefsReplaced, 0);
    });
  });

  test('clearAllData borra entrenos, rutinas, pesos y Salud; conserva el resto',
      () async {
    final exercisesBefore = await db.select(db.exercises).get();
    await prefs.setString('demo.ids', '{"sessions":["x"]}');
    await backup.clearAllData();
    expect(await db.select(db.workoutSessions).get(), isEmpty);
    expect(await db.select(db.loggedExercises).get(), isEmpty);
    expect(await db.select(db.loggedSets).get(), isEmpty);
    expect(await db.select(db.routines).get(), isEmpty);
    expect(await db.select(db.routineDays).get(), isEmpty);
    expect(await db.select(db.routineExercises).get(), isEmpty);
    expect(await db.select(db.bodyweightEntries).get(), isEmpty);
    // (El == generado compara las listas de músculos por identidad.)
    expect((await db.select(db.exercises).get()).map((e) => e.toString()),
        exercisesBefore.map((e) => e.toString()));
    expect(prefs.getKeys().where((k) => k.startsWith('health.')), isEmpty);
    expect(prefs.getString('demo.ids'), isNull);
    expect(prefs.getString('settings.weightUnit'), 'lbs');
    expect(prefs.getKeys().where((k) => k.startsWith('settings.restForExercise.')),
        hasLength(1));
    expect(prefs.getString('backup.lastExportAt'), isNotNull);
    expect(prefs.getString('other.unrelated'), 'no se toca');
    expect(prefsReplaced, 1);
  });

  test('fileNameFor', () {
    expect(BackupService.fileNameFor(DateTime(2026, 12, 3, 9, 5)),
        'gym-tracker-backup-2026-12-03-0905.json');
  });
}
