import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../providers/clock_provider.dart';
import '../providers/id_provider.dart';
import '../utils/formatters.dart';

class DemoDataResult {
  const DemoDataResult({
    required this.sessions,
    required this.routines,
    required this.bodyweightEntries,
  });

  final int sessions;
  final int routines;
  final int bodyweightEntries;
}

/// IDs de las filas raíz creadas por [DemoDataService.generate] (las filas
/// hijas — días, ejercicios de rutina, ejercicios registrados y series —
/// se localizan a partir de ellas).
class DemoDataIds {
  const DemoDataIds({
    this.sessionIds = const <String>[],
    this.routineIds = const <String>[],
    this.bodyweightIds = const <String>[],
  });

  static const empty = DemoDataIds();

  final List<String> sessionIds;
  final List<String> routineIds;
  final List<String> bodyweightIds;

  bool get isEmpty =>
      sessionIds.isEmpty && routineIds.isEmpty && bodyweightIds.isEmpty;

  DemoDataIds merge(DemoDataIds other) => DemoDataIds(
        sessionIds: {...sessionIds, ...other.sessionIds}.toList(),
        routineIds: {...routineIds, ...other.routineIds}.toList(),
        bodyweightIds: {...bodyweightIds, ...other.bodyweightIds}.toList(),
      );

  Map<String, Object> toJson() => {
        'sessions': sessionIds,
        'routines': routineIds,
        'bodyweight': bodyweightIds,
      };

  static DemoDataIds fromJson(Object? json) {
    if (json is! Map) return empty;
    List<String> list(Object? v) =>
        v is List ? v.whereType<String>().toList() : const <String>[];
    return DemoDataIds(
      sessionIds: list(json['sessions']),
      routineIds: list(json['routines']),
      bodyweightIds: list(json['bodyweight']),
    );
  }
}

/// Genera (y sabe quitar) datos de prueba.
///
/// Los IDs de lo generado se guardan en la preferencia [idsKey], de modo que
/// [removeDemoData] borra exactamente eso y nada de los datos reales.
class DemoDataService {
  DemoDataService({
    required AppDatabase db,
    required Clock clock,
    required IdGenerator idGenerator,
    SharedPreferences? prefs,
  })  : _db = db,
        _clock = clock,
        _idGen = idGenerator,
        _prefs = prefs;

  final AppDatabase _db;
  final Clock _clock;
  final IdGenerator _idGen;
  final SharedPreferences? _prefs;

  /// Preferencia con los [DemoDataIds] (JSON). Viaja en las copias de
  /// seguridad para que lo restaurado siga marcado como datos de prueba.
  static const idsKey = 'demo.ids';

  static const _routineTemplates = <String, List<_ExercisePlan>>{
    'Push A': [
      _ExercisePlan('Press de banca', baseKg: 50, increment: 1.0, working: 3, reps: [8, 7, 6]),
      _ExercisePlan('Press militar', baseKg: 30, increment: 0.5, working: 3, reps: [10, 8, 6]),
      _ExercisePlan('Elevaciones laterales', baseKg: 6, increment: 0.25, working: 3, reps: [12, 12, 10]),
      _ExercisePlan('Extensión de tríceps en polea', baseKg: 20, increment: 0.5, working: 3, reps: [12, 10, 10]),
    ],
    'Pull A': [
      _ExercisePlan('Dominadas', baseKg: 0, increment: 0.5, working: 3, reps: [8, 7, 6]),
      _ExercisePlan('Remo con barra', baseKg: 45, increment: 1.0, working: 3, reps: [8, 8, 8]),
      _ExercisePlan('Curl con barra', baseKg: 15, increment: 0.5, working: 3, reps: [10, 10, 8]),
    ],
    'Piernas A': [
      _ExercisePlan('Sentadilla', baseKg: 60, increment: 1.5, working: 3, reps: [8, 7, 6]),
      _ExercisePlan('Peso muerto', baseKg: 70, increment: 1.5, working: 3, reps: [6, 5, 5]),
      _ExercisePlan('Curl de pierna', baseKg: 25, increment: 0.5, working: 3, reps: [12, 10, 10]),
      _ExercisePlan('Elevaciones de gemelo', baseKg: 40, increment: 0.5, working: 4, reps: [15, 15, 12, 12]),
    ],
  };

  Future<DemoDataResult> generate({int days = 90}) async {
    final now = _clock();
    final rng = math.Random(7);

    final exercises = await _db.select(_db.exercises).get();
    final byName = <String, ExerciseRow>{
      for (final e in exercises) e.name.toLowerCase(): e,
    };

    int sessionCount = 0;
    int weightCount = 0;
    int routineCount = 0;
    final createdSessions = <String>[];
    final createdRoutines = <String>[];
    final createdWeights = <String>[];
    final firstDay = addDays(now, -days);

    await _db.transaction(() async {
      // ── Rutinas ──
      final routineNames = _routineTemplates.keys.toList();
      for (final name in routineNames) {
        final routineId = _idGen();
        final dayId = _idGen();
        createdRoutines.add(routineId);
        await _db.into(_db.routines).insert(
              RoutinesCompanion.insert(
                id: routineId,
                name: name,
                description: const Value('Generada como datos de prueba'),
                createdAt: firstDay,
                updatedAt: now,
              ),
            );
        await _db.into(_db.routineDays).insert(
              RoutineDaysCompanion.insert(
                id: dayId,
                routineId: routineId,
                name: 'Día único',
                orderInRoutine: 0,
                createdAt: firstDay,
                updatedAt: now,
              ),
            );
        final plans = _routineTemplates[name]!;
        for (var i = 0; i < plans.length; i++) {
          final ex = byName[plans[i].exerciseName.toLowerCase()];
          if (ex == null) continue;
          await _db.into(_db.routineExercises).insert(
                RoutineExercisesCompanion.insert(
                  id: _idGen(),
                  routineDayId: dayId,
                  exerciseId: ex.id,
                  orderInDay: i,
                  targetSets: plans[i].working,
                  targetRepsMin: plans[i].reps.reduce(math.min),
                  targetRepsMax: plans[i].reps.reduce(math.max),
                  createdAt: firstDay,
                  updatedAt: now,
                ),
              );
        }
        routineCount++;
      }

      // ── Sesiones (4 por semana, P/P/L rotando, días intercalados) ──
      // 90 días / 1.75 = ~51 sesiones
      final intervalDays = 7 / 4;
      final totalSessions = (days / intervalDays).floor();
      for (var i = 0; i < totalSessions; i++) {
        final daysAgo = days - (i * intervalDays).round();
        if (daysAgo < 0) break;
        final routineName = routineNames[i % routineNames.length];
        final plans = _routineTemplates[routineName]!;
        final sessionIndexForRoutine = i ~/ routineNames.length;

        final base = addDays(now, -daysAgo);
        final startedAt = DateTime(
          base.year,
          base.month,
          base.day,
          17 + rng.nextInt(3), // 17-19h
          rng.nextInt(60),
        );
        final durationMin = 45 + rng.nextInt(35); // 45-80 min
        final endedAt = startedAt.add(Duration(minutes: durationMin));

        final sessionId = _idGen();
        createdSessions.add(sessionId);
        await _db.into(_db.workoutSessions).insert(
              WorkoutSessionsCompanion.insert(
                id: sessionId,
                startedAt: startedAt,
                endedAt: Value(endedAt),
                createdAt: startedAt,
                updatedAt: endedAt,
              ),
            );

        for (var exIdx = 0; exIdx < plans.length; exIdx++) {
          final plan = plans[exIdx];
          final ex = byName[plan.exerciseName.toLowerCase()];
          if (ex == null) continue;

          final loggedId = _idGen();
          await _db.into(_db.loggedExercises).insert(
                LoggedExercisesCompanion.insert(
                  id: loggedId,
                  sessionId: sessionId,
                  exerciseId: ex.id,
                  orderInSession: exIdx,
                  createdAt: startedAt,
                  updatedAt: startedAt,
                ),
              );

          final workingWeight = (plan.baseKg +
                  plan.increment * sessionIndexForRoutine) +
              (rng.nextDouble() - 0.5) * 1.0;
          final roundedWorking =
              (workingWeight * 2).round() / 2; // redondeo a 0.5

          var setNum = 1;

          // Warmup (40-60% del peso, salvo bodyweight)
          if (plan.baseKg > 0) {
            await _db.into(_db.loggedSets).insert(
                  LoggedSetsCompanion.insert(
                    id: _idGen(),
                    loggedExerciseId: loggedId,
                    setNumber: setNum++,
                    weightKg: (roundedWorking * 0.5 * 2).round() / 2,
                    reps: 10,
                    isWarmup: const Value(true),
                    completedAt: Value(startedAt),
                    createdAt: startedAt,
                    updatedAt: startedAt,
                  ),
                );
          }

          // Working sets
          for (var s = 0; s < plan.working; s++) {
            final reps = plan.reps[s.clamp(0, plan.reps.length - 1)];
            await _db.into(_db.loggedSets).insert(
                  LoggedSetsCompanion.insert(
                    id: _idGen(),
                    loggedExerciseId: loggedId,
                    setNumber: setNum++,
                    weightKg: roundedWorking,
                    reps: reps + (rng.nextDouble() < 0.2 ? 1 : 0),
                    rpe: Value<double?>(
                      7.0 + rng.nextInt(3).toDouble() * 0.5,
                    ),
                    completedAt: Value(startedAt.add(
                      Duration(minutes: exIdx * 8 + s * 2),
                    )),
                    createdAt: startedAt,
                    updatedAt: startedAt,
                  ),
                );
          }
        }
        sessionCount++;
      }

      // ── Peso corporal (2-3 entradas por semana, tendencia +3.5kg) ──
      const startWeight = 70.0;
      const endWeight = 73.5;
      final weightEntries = (days * 2.5 / 7).round();
      for (var i = 0; i < weightEntries; i++) {
        final progress = i / weightEntries;
        final daysAgo = days - (progress * days).round();
        final weight = startWeight +
            (endWeight - startWeight) * progress +
            (rng.nextDouble() - 0.5) * 0.8;
        final rounded = (weight * 10).round() / 10;
        final measuredAt =
            addDays(now, -daysAgo).subtract(const Duration(hours: 8));
        final weightId = _idGen();
        createdWeights.add(weightId);
        await _db.into(_db.bodyweightEntries).insert(
              BodyweightEntriesCompanion.insert(
                id: weightId,
                weightKg: rounded,
                measuredAt: measuredAt,
                createdAt: measuredAt,
                updatedAt: measuredAt,
              ),
            );
        weightCount++;
      }

      // Dentro de la transacción (antes del commit) para que quien observe
      // las tablas ya encuentre los ids al recibir el aviso de cambios. Si la
      // transacción fallase, los ids apuntarían a filas inexistentes: inocuo.
      await _saveIds(
        loadIds().merge(
          DemoDataIds(
            sessionIds: createdSessions,
            routineIds: createdRoutines,
            bodyweightIds: createdWeights,
          ),
        ),
      );
    });

    return DemoDataResult(
      sessions: sessionCount,
      routines: routineCount,
      bodyweightEntries: weightCount,
    );
  }

  /// Borra TODAS las sesiones, rutinas y pesos (no solo los de prueba).
  /// Se mantiene por compatibilidad: para "borrar todos los datos" usa
  /// `BackupService.clearAllData()` (también borra los datos de Salud) y
  /// para quitar solo lo generado, [removeDemoData].
  Future<void> clearAll() async {
    await _db.transaction(() async {
      await _db.delete(_db.loggedSets).go();
      await _db.delete(_db.loggedExercises).go();
      await _db.delete(_db.workoutSessions).go();
      await _db.delete(_db.routineExercises).go();
      await _db.delete(_db.routineDays).go();
      await _db.delete(_db.routines).go();
      await _db.delete(_db.bodyweightEntries).go();
    });
    await _prefs?.remove(idsKey);
  }

  /// IDs de datos de prueba registrados (vacío si no hay o no hay prefs).
  DemoDataIds loadIds() {
    final raw = _prefs?.getString(idsKey);
    if (raw == null) return DemoDataIds.empty;
    try {
      return DemoDataIds.fromJson(jsonDecode(raw));
    } on FormatException {
      return DemoDataIds.empty;
    }
  }

  Future<void> _saveIds(DemoDataIds ids) async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (ids.isEmpty) {
      await prefs.remove(idsKey);
    } else {
      await prefs.setString(idsKey, jsonEncode(ids.toJson()));
    }
  }

  /// ¿Queda algún dato de prueba visible (no borrado)?
  Future<bool> hasDemoData() async {
    final ids = loadIds();
    if (ids.isEmpty) return false;
    return await _anyAlive(
          _db.workoutSessions,
          _db.workoutSessions.id,
          _db.workoutSessions.deletedAt,
          ids.sessionIds,
        ) ||
        await _anyAlive(
          _db.routines,
          _db.routines.id,
          _db.routines.deletedAt,
          ids.routineIds,
        ) ||
        await _anyAlive(
          _db.bodyweightEntries,
          _db.bodyweightEntries.id,
          _db.bodyweightEntries.deletedAt,
          ids.bodyweightIds,
        );
  }

  /// [hasDemoData] reactivo: se recalcula cuando cambian sesiones, rutinas o
  /// pesos (generar, quitar, restaurar y borrar tocan siempre esas tablas).
  Stream<bool> watchHasDemoData() {
    // Consulta "vacía" que drift vuelve a emitir con cada cambio en esas
    // tablas (y una vez al empezar); asyncMap evalúa en orden.
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: {_db.workoutSessions, _db.routines, _db.bodyweightEntries},
        )
        .watch()
        .asyncMap((_) => hasDemoData())
        .distinct();
  }

  /// Borra (de verdad, no lógicamente) SOLO lo creado por [generate]: sus
  /// sesiones con sus ejercicios y series, sus rutinas con días y ejercicios
  /// y sus pesos. Las sesiones reales que se empezaron desde una rutina de
  /// prueba se conservan (pierden el enlace a la rutina). Devuelve cuánto se
  /// ha borrado.
  Future<DemoDataResult> removeDemoData() async {
    final ids = loadIds();
    var sessions = 0;
    var routines = 0;
    var weights = 0;
    if (!ids.isEmpty) {
      await _db.transaction(() async {
        for (final chunk in _chunks(ids.sessionIds)) {
          final loggedIds = await (_db.selectOnly(_db.loggedExercises)
                ..addColumns([_db.loggedExercises.id])
                ..where(_db.loggedExercises.sessionId.isIn(chunk)))
              .map((r) => r.read(_db.loggedExercises.id)!)
              .get();
          for (final loggedChunk in _chunks(loggedIds)) {
            await (_db.delete(_db.loggedSets)
                  ..where((t) => t.loggedExerciseId.isIn(loggedChunk)))
                .go();
          }
          await (_db.delete(_db.loggedExercises)
                ..where((t) => t.sessionId.isIn(chunk)))
              .go();
          sessions += await (_db.delete(_db.workoutSessions)
                ..where((t) => t.id.isIn(chunk)))
              .go();
        }
        for (final chunk in _chunks(ids.routineIds)) {
          final dayIds = await (_db.selectOnly(_db.routineDays)
                ..addColumns([_db.routineDays.id])
                ..where(_db.routineDays.routineId.isIn(chunk)))
              .map((r) => r.read(_db.routineDays.id)!)
              .get();
          for (final dayChunk in _chunks(dayIds)) {
            await (_db.update(_db.workoutSessions)
                  ..where((t) => t.routineDayId.isIn(dayChunk)))
                .write(
              const WorkoutSessionsCompanion(routineDayId: Value(null)),
            );
            await (_db.delete(_db.routineExercises)
                  ..where((t) => t.routineDayId.isIn(dayChunk)))
                .go();
            await (_db.delete(_db.routineDays)
                  ..where((t) => t.id.isIn(dayChunk)))
                .go();
          }
          routines += await (_db.delete(_db.routines)
                ..where((t) => t.id.isIn(chunk)))
              .go();
        }
        for (final chunk in _chunks(ids.bodyweightIds)) {
          weights += await (_db.delete(_db.bodyweightEntries)
                ..where((t) => t.id.isIn(chunk)))
              .go();
        }
      });
    }
    await _prefs?.remove(idsKey);
    return DemoDataResult(
      sessions: sessions,
      routines: routines,
      bodyweightEntries: weights,
    );
  }

  Future<bool> _anyAlive(
    TableInfo<Table, dynamic> table,
    GeneratedColumn<String> idColumn,
    GeneratedColumn<DateTime> deletedAt,
    List<String> ids,
  ) async {
    for (final chunk in _chunks(ids)) {
      final count = idColumn.count();
      final query = _db.selectOnly(table)
        ..addColumns([count])
        ..where(idColumn.isIn(chunk) & deletedAt.isNull());
      final row = await query.getSingle();
      if ((row.read(count) ?? 0) > 0) return true;
    }
    return false;
  }

  /// Trocea listas largas para no pasar del límite de variables de SQLite.
  static Iterable<List<String>> _chunks(List<String> values) sync* {
    const size = 500;
    for (var i = 0; i < values.length; i += size) {
      yield values.sublist(i, math.min(i + size, values.length));
    }
  }
}

class _ExercisePlan {
  const _ExercisePlan(
    this.exerciseName, {
    required this.baseKg,
    required this.increment,
    required this.working,
    required this.reps,
  });

  final String exerciseName;
  final double baseKg;
  final double increment;
  final int working;
  final List<int> reps;
}
