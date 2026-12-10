import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/queries/previous_performance.dart';
import '../../../core/domain/catalog_source.dart';
import '../../../core/domain/muscle_group.dart';
import '../../../core/domain/progression.dart';
import '../../../core/domain/set_metrics.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/providers/id_provider.dart';

/// Salto de peso (kg) de la doble progresión para un ejercicio. Lo decide
/// quien llama (ajustes del usuario); por defecto, según el material.
typedef IncrementResolver = double Function(ExerciseRow exercise);

double _defaultIncrement(ExerciseRow exercise) =>
    defaultIncrementKg(exercise.equipment);

/// Series de trabajo completadas como entrada de [suggestProgression].
List<ProgressionSet> progressionSetsOf(Iterable<LoggedSetRow> sets) => [
      for (final s in sets)
        if (s.isCompleted && !s.isWarmup)
          (weightKg: s.weightKg, reps: s.reps, rpe: s.rpe),
    ];

class LoggedExerciseWithDetails {
  const LoggedExerciseWithDetails({
    required this.logged,
    required this.exercise,
  });

  final LoggedExerciseRow logged;
  final ExerciseRow exercise;
}

/// Resultado de [WorkoutRepository.endSession].
enum EndSessionResult {
  /// Había series completadas: la sesión queda guardada en el historial.
  saved,

  /// No quedaba ninguna serie completada: la sesión se ha descartado
  /// (borrado lógico) y no aparecerá en el historial.
  discardedEmpty,
}

/// Totales en vivo de una sesión (cabecera de la sesión activa).
class SessionLiveStats {
  const SessionLiveStats({
    required this.completedSets,
    required this.volumeKg,
    required this.exerciseCount,
    this.totalSets = 0,
  });

  static const empty =
      SessionLiveStats(completedSets: 0, volumeKg: 0, exerciseCount: 0);

  /// Series marcadas como completadas (incluye calentamiento).
  final int completedSets;

  /// Volumen de las series completadas que no son de calentamiento
  /// (peso × reps), igual que en el historial.
  final double volumeKg;

  /// Ejercicios (no borrados) de la sesión, tengan o no series completadas.
  final int exerciseCount;

  /// Todas las series vivas de la sesión, completadas o borrador.
  final int totalSets;

  /// Series en borrador (sin marcar como completadas).
  int get incompleteSets => totalSets - completedSets;

  @override
  bool operator ==(Object other) =>
      other is SessionLiveStats &&
      other.completedSets == completedSets &&
      other.volumeKg == volumeKg &&
      other.exerciseCount == exerciseCount &&
      other.totalSets == totalSets;

  @override
  int get hashCode =>
      Object.hash(completedSets, volumeKg, exerciseCount, totalSets);

  @override
  String toString() => 'SessionLiveStats(completedSets: $completedSets, '
      'volumeKg: $volumeKg, exerciseCount: $exerciseCount, '
      'totalSets: $totalSets)';
}

/// Sesión activa y sus ejercicios/series.
///
/// Modelo de series "borrador": la tabla de series de la sesión activa se
/// persiste fila a fila como `LoggedSets` con `isCompleted = false` hasta que
/// el usuario marca ✓ ([updateSetFields] con `isCompleted: true`). Así no se
/// pierde nada si el sistema mata la PWA a mitad de entreno. Al terminar
/// ([endSession]) los borradores se descartan. Las consultas de historial,
/// estadísticas y récords solo cuentan series completadas.
class WorkoutRepository {
  WorkoutRepository({
    required AppDatabase database,
    required Clock clock,
    required IdGenerator idGenerator,
  })  : _db = database,
        _clock = clock,
        _idGenerator = idGenerator;

  final AppDatabase _db;
  final Clock _clock;
  final IdGenerator _idGenerator;

  /// Máximo de series que [addLoggedExercise] precarga desde la última vez.
  static const maxPrefilledSets = 6;

  Stream<List<ExerciseRow>> watchExercises() {
    final query = _db.select(_db.exercises)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.watch();
  }

  Future<ExerciseRow> createExercise({
    required String name,
    required List<MuscleGroup> primaryMuscles,
    String? equipment,
    bool isCompound = false,
  }) async {
    final now = _clock();
    final id = _idGenerator();
    await _db.into(_db.exercises).insert(
          ExercisesCompanion.insert(
            id: id,
            name: name,
            primaryMuscles: primaryMuscles,
            equipment: Value(equipment),
            source: CatalogSource.user,
            isCompound: Value(isCompound),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (_db.select(_db.exercises)..where((t) => t.id.equals(id)))
        .getSingle();
  }

  Stream<WorkoutSessionRow?> watchActiveSession() {
    final query = _db.select(_db.workoutSessions)
      ..where((t) => t.endedAt.isNull() & t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
      ..limit(1);
    return query.watchSingleOrNull();
  }

  Future<WorkoutSessionRow?> getActiveSession() {
    final query = _db.select(_db.workoutSessions)
      ..where((t) => t.endedAt.isNull() & t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
      ..limit(1);
    return query.getSingleOrNull();
  }

  /// Empieza una sesión con los ejercicios del primer día de la rutina.
  ///
  /// Por cada ejercicio crea `targetSets` series borrador (incompletas)
  /// precargadas con el objetivo de la doble progresión
  /// ([suggestProgression]) calculado sobre la última sesión terminada con
  /// ese ejercicio: la serie i parte de la i-ésima serie de trabajo de
  /// entonces (si había menos, de la última). Si nunca se ha hecho, 0 kg y
  /// `targetRepsMin` reps.
  Future<WorkoutSessionRow> startSessionFromRoutine(
    String routineId, {
    IncrementResolver? incrementKgFor,
  }) {
    return _db.transaction(() async {
      final day = await (_db.select(_db.routineDays)
            ..where((t) =>
                t.routineId.equals(routineId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.orderInRoutine)])
            ..limit(1))
          .getSingleOrNull();

      final now = _clock();
      final sessionId = _idGenerator();
      await _db.into(_db.workoutSessions).insert(
            WorkoutSessionsCompanion.insert(
              id: sessionId,
              startedAt: now,
              createdAt: now,
              updatedAt: now,
              routineDayId: Value(day?.id),
            ),
          );

      if (day != null) {
        final routineExercises = await (_db.select(_db.routineExercises)
              ..where((t) =>
                  t.routineDayId.equals(day.id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.orderInDay)]))
            .get();
        for (var i = 0; i < routineExercises.length; i++) {
          final re = routineExercises[i];
          final loggedId = _idGenerator();
          await _db.into(_db.loggedExercises).insert(
                LoggedExercisesCompanion.insert(
                  id: loggedId,
                  sessionId: sessionId,
                  exerciseId: re.exerciseId,
                  orderInSession: i,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          await _insertRoutineDrafts(
            loggedExerciseId: loggedId,
            routineExercise: re,
            excludingSessionId: sessionId,
            incrementKgFor: incrementKgFor,
            now: now,
          );
        }
      }

      return (_db.select(_db.workoutSessions)
            ..where((t) => t.id.equals(sessionId)))
          .getSingle();
    });
  }

  /// Nueva sesión con los mismos ejercicios que [sourceSessionId] y, para
  /// cada uno, una serie borrador por cada serie COMPLETADA de la sesión
  /// original (mismo peso, reps y calentamiento). Si un ejercicio no tenía
  /// ninguna serie completada se le pone una serie vacía.
  Future<WorkoutSessionRow> repeatSession(String sourceSessionId) {
    return _db.transaction(() async {
      final source = await (_db.select(_db.loggedExercises)
            ..where((t) =>
                t.sessionId.equals(sourceSessionId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.orderInSession)]))
          .get();
      final now = _clock();
      final newSessionId = _idGenerator();
      await _db.into(_db.workoutSessions).insert(
            WorkoutSessionsCompanion.insert(
              id: newSessionId,
              startedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );
      for (var i = 0; i < source.length; i++) {
        final loggedId = _idGenerator();
        await _db.into(_db.loggedExercises).insert(
              LoggedExercisesCompanion.insert(
                id: loggedId,
                sessionId: newSessionId,
                exerciseId: source[i].exerciseId,
                orderInSession: i,
                createdAt: now,
                updatedAt: now,
              ),
            );
        final completed = await (_db.select(_db.loggedSets)
              ..where((t) =>
                  t.loggedExerciseId.equals(source[i].id) &
                  t.deletedAt.isNull() &
                  t.isCompleted.equals(true))
              ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
            .get();
        if (completed.isEmpty) {
          await _insertSet(
            loggedExerciseId: loggedId,
            setNumber: 1,
            weightKg: 0,
            reps: 0,
            isCompleted: false,
            now: now,
          );
          continue;
        }
        for (var s = 0; s < completed.length; s++) {
          await _insertSet(
            loggedExerciseId: loggedId,
            setNumber: s + 1,
            weightKg: completed[s].weightKg,
            reps: completed[s].reps,
            isWarmup: completed[s].isWarmup,
            isCompleted: false,
            now: now,
          );
        }
      }
      return (_db.select(_db.workoutSessions)
            ..where((t) => t.id.equals(newSessionId)))
          .getSingle();
    });
  }

  Future<WorkoutSessionRow> startSession() async {
    final now = _clock();
    final id = _idGenerator();
    await _db.into(_db.workoutSessions).insert(
          WorkoutSessionsCompanion.insert(
            id: id,
            startedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (_db.select(_db.workoutSessions)..where((t) => t.id.equals(id)))
        .getSingle();
  }

  /// Termina la sesión, en una sola transacción:
  /// 1. Borra (lógicamente) las series sin completar y renumera las que
  ///    quedan de cada ejercicio a 1..n.
  /// 2. Borra los ejercicios que se quedan sin ninguna serie completada.
  /// 3. Si la sesión no tiene ya ninguna serie completada, la descarta
  ///    (borrado lógico) y devuelve [EndSessionResult.discardedEmpty]; si no,
  ///    fija `endedAt` y devuelve [EndSessionResult.saved].
  Future<EndSessionResult> endSession(String sessionId) {
    return _db.transaction(() async {
      final now = _clock();
      final logged = await (_db.select(_db.loggedExercises)
            ..where((t) =>
                t.sessionId.equals(sessionId) & t.deletedAt.isNull()))
          .get();
      final loggedIds = logged.map((e) => e.id).toList(growable: false);

      if (loggedIds.isNotEmpty) {
        await (_db.update(_db.loggedSets)
              ..where((t) =>
                  t.loggedExerciseId.isIn(loggedIds) &
                  t.deletedAt.isNull() &
                  t.isCompleted.equals(false)))
            .write(
          LoggedSetsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
        );
      }

      var completedSets = 0;
      for (final exercise in logged) {
        final remaining = await _renumberSets(exercise.id, now);
        if (remaining == 0) {
          await (_db.update(_db.loggedExercises)
                ..where((t) => t.id.equals(exercise.id)))
              .write(
            LoggedExercisesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
        }
        completedSets += remaining;
      }

      final discard = completedSets == 0;
      await (_db.update(_db.workoutSessions)
            ..where((t) => t.id.equals(sessionId)))
          .write(
        WorkoutSessionsCompanion(
          endedAt: Value(now),
          deletedAt: discard ? Value(now) : const Value.absent(),
          updatedAt: Value(now),
        ),
      );
      return discard
          ? EndSessionResult.discardedEmpty
          : EndSessionResult.saved;
    });
  }

  Future<void> cancelSession(String sessionId) async {
    final now = _clock();
    await (_db.update(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(
      WorkoutSessionsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// Series sin completar (borradores) de la sesión, p. ej. para avisar
  /// antes de terminar de que se van a descartar.
  Future<int> countIncompleteSets(String sessionId) async {
    final count = _db.loggedSets.id.count();
    final query = _db.selectOnly(_db.loggedSets).join([
      innerJoin(
        _db.loggedExercises,
        _db.loggedExercises.id.equalsExp(_db.loggedSets.loggedExerciseId),
        useColumns: false,
      ),
    ])
      ..addColumns([count])
      ..where(
        _db.loggedExercises.sessionId.equals(sessionId) &
            _db.loggedExercises.deletedAt.isNull() &
            _db.loggedSets.deletedAt.isNull() &
            _db.loggedSets.isCompleted.equals(false),
      );
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// Totales en vivo de la sesión: series completadas, volumen (completadas
  /// sin calentamiento) y nº de ejercicios. Emite en cada cambio.
  Stream<SessionLiveStats> watchSessionLiveStats(String sessionId) {
    final loggedExercises = _db.loggedExercises;
    final loggedSets = _db.loggedSets;
    final query = _db.select(loggedExercises).join([
      leftOuterJoin(
        loggedSets,
        loggedSets.loggedExerciseId.equalsExp(loggedExercises.id) &
            loggedSets.deletedAt.isNull(),
      ),
    ])
      ..where(loggedExercises.sessionId.equals(sessionId) &
          loggedExercises.deletedAt.isNull());
    return query.watch().map((rows) {
      final exerciseIds = <String>{};
      final seenSets = <String>{};
      var completed = 0;
      var total = 0;
      var volume = 0.0;
      for (final row in rows) {
        exerciseIds.add(row.readTable(loggedExercises).id);
        final set = row.readTableOrNull(loggedSets);
        if (set == null || !seenSets.add(set.id)) continue;
        total++;
        if (set.isCompleted) {
          completed++;
          volume += set.workingVolumeKg;
        }
      }
      return SessionLiveStats(
        completedSets: completed,
        volumeKg: volume,
        exerciseCount: exerciseIds.length,
        totalSets: total,
      );
    }).distinct();
  }

  Stream<List<LoggedExerciseWithDetails>> watchLoggedExercises(
    String sessionId,
  ) {
    final query = _db.select(_db.loggedExercises).join([
      innerJoin(
        _db.exercises,
        _db.exercises.id.equalsExp(_db.loggedExercises.exerciseId),
      ),
    ])
      ..where(_db.loggedExercises.sessionId.equals(sessionId) &
          _db.loggedExercises.deletedAt.isNull())
      ..orderBy([OrderingTerm.asc(_db.loggedExercises.orderInSession)]);
    return query.watch().map(
          (rows) => rows
              .map(
                (row) => LoggedExerciseWithDetails(
                  logged: row.readTable(_db.loggedExercises),
                  exercise: row.readTable(_db.exercises),
                ),
              )
              .toList(growable: false),
        );
  }

  /// Añade un ejercicio al final de la sesión.
  ///
  /// Si la sesión viene de una rutina que incluye el ejercicio, se precarga
  /// igual que al empezarla (objetivo de la doble progresión). Si no, series
  /// borrador que replican las series de trabajo completadas de la última
  /// sesión terminada en la que se hizo (como mucho [maxPrefilledSets]); si
  /// nunca se ha hecho, una serie vacía (0 kg, 0 reps).
  Future<LoggedExerciseRow> addLoggedExercise({
    required String sessionId,
    required String exerciseId,
    IncrementResolver? incrementKgFor,
  }) {
    return _db.transaction(() async {
      final now = _clock();
      final existing = await (_db.select(_db.loggedExercises)
            ..where((t) =>
                t.sessionId.equals(sessionId) & t.deletedAt.isNull()))
          .get();
      final nextOrder = existing.isEmpty
          ? 0
          : existing.map((e) => e.orderInSession).reduce(math.max) + 1;
      final id = _idGenerator();
      await _db.into(_db.loggedExercises).insert(
            LoggedExercisesCompanion.insert(
              id: id,
              sessionId: sessionId,
              exerciseId: exerciseId,
              orderInSession: nextOrder,
              createdAt: now,
              updatedAt: now,
            ),
          );

      final routineExercise =
          await routineExerciseInSession(sessionId, exerciseId);
      if (routineExercise != null && routineExercise.targetSets > 0) {
        await _insertRoutineDrafts(
          loggedExerciseId: id,
          routineExercise: routineExercise,
          excludingSessionId: sessionId,
          incrementKgFor: incrementKgFor,
          now: now,
        );
        return (_db.select(_db.loggedExercises)
              ..where((t) => t.id.equals(id)))
            .getSingle();
      }

      final previous = await _previousWorkingSets(
        exerciseId,
        excludingSessionId: sessionId,
      );
      if (previous.isEmpty) {
        await _insertSet(
          loggedExerciseId: id,
          setNumber: 1,
          weightKg: 0,
          reps: 0,
          isCompleted: false,
          now: now,
        );
      } else {
        final count = math.min(previous.length, maxPrefilledSets);
        for (var s = 0; s < count; s++) {
          await _insertSet(
            loggedExerciseId: id,
            setNumber: s + 1,
            weightKg: previous[s].weightKg,
            reps: previous[s].reps,
            isCompleted: false,
            now: now,
          );
        }
      }
      return (_db.select(_db.loggedExercises)..where((t) => t.id.equals(id)))
          .getSingle();
    });
  }

  Future<void> removeLoggedExercise(String loggedExerciseId) async {
    final now = _clock();
    await (_db.update(_db.loggedExercises)
          ..where((t) => t.id.equals(loggedExerciseId)))
        .write(
      LoggedExercisesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> moveLoggedExercise({
    required String sessionId,
    required String loggedExerciseId,
    required int delta,
  }) async {
    final now = _clock();
    return _db.transaction(() async {
      final ordered = await (_db.select(_db.loggedExercises)
            ..where((t) =>
                t.sessionId.equals(sessionId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.orderInSession)]))
          .get();
      final index =
          ordered.indexWhere((e) => e.id == loggedExerciseId);
      if (index < 0) return;
      final newIndex = index + delta;
      if (newIndex < 0 || newIndex >= ordered.length) return;
      final moved = ordered.removeAt(index);
      ordered.insert(newIndex, moved);
      for (var i = 0; i < ordered.length; i++) {
        if (ordered[i].orderInSession == i) continue;
        await (_db.update(_db.loggedExercises)
              ..where((t) => t.id.equals(ordered[i].id)))
            .write(
          LoggedExercisesCompanion(
            orderInSession: Value(i),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  Future<void> reorderLoggedExercises({
    required String sessionId,
    required List<String> orderedIds,
  }) async {
    final now = _clock();
    return _db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        await (_db.update(_db.loggedExercises)
              ..where((t) => t.id.equals(orderedIds[i])))
            .write(
          LoggedExercisesCompanion(
            orderInSession: Value(i),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  /// Todas las series vivas del ejercicio registrado (completadas y
  /// borradores), por `setNumber`.
  Stream<List<LoggedSetRow>> watchSets(String loggedExerciseId) {
    final query = _db.select(_db.loggedSets)
      ..where((t) =>
          t.loggedExerciseId.equals(loggedExerciseId) & t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]);
    return query.watch();
  }

  /// Añade una serie al final del ejercicio. Por defecto ya completada
  /// (`completedAt` = ahora); con `isCompleted: false` es un borrador de la
  /// tabla de series (`completedAt` = null).
  Future<LoggedSetRow> addSet({
    required String loggedExerciseId,
    required double weightKg,
    required int reps,
    double? rpe,
    bool isWarmup = false,
    bool isCompleted = true,
  }) {
    return _db.transaction(() async {
      final now = _clock();
      final existing = await (_db.select(_db.loggedSets)
            ..where((t) =>
                t.loggedExerciseId.equals(loggedExerciseId) &
                t.deletedAt.isNull()))
          .get();
      final nextNumber = existing.isEmpty
          ? 1
          : existing.map((s) => s.setNumber).reduce(math.max) + 1;
      final id = await _insertSet(
        loggedExerciseId: loggedExerciseId,
        setNumber: nextNumber,
        weightKg: weightKg,
        reps: reps,
        rpe: rpe,
        isWarmup: isWarmup,
        isCompleted: isCompleted,
        now: now,
      );
      return (_db.select(_db.loggedSets)..where((t) => t.id.equals(id)))
          .getSingle();
    });
  }

  /// Borra (lógicamente) la serie y renumera las que quedan en su ejercicio
  /// a 1..n.
  Future<void> deleteSet(String setId) {
    return _db.transaction(() async {
      final now = _clock();
      final set = await (_db.select(_db.loggedSets)
            ..where((t) => t.id.equals(setId)))
          .getSingleOrNull();
      if (set == null) return;
      await (_db.update(_db.loggedSets)..where((t) => t.id.equals(setId)))
          .write(
        LoggedSetsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      await _renumberSets(set.loggedExerciseId, now);
    });
  }

  /// Edición completa de una serie (diálogo de edición). Se mantiene por
  /// compatibilidad; para la tabla de series usa [updateSetFields].
  Future<void> updateSet({
    required String setId,
    required double weightKg,
    required int reps,
    double? rpe,
    bool isWarmup = false,
  }) async {
    final now = _clock();
    await (_db.update(_db.loggedSets)..where((t) => t.id.equals(setId)))
        .write(
      LoggedSetsCompanion(
        weightKg: Value(weightKg),
        reps: Value(reps),
        rpe: Value(rpe),
        isWarmup: Value(isWarmup),
        updatedAt: Value(now),
      ),
    );
  }

  /// Actualización parcial de una fila de la tabla de series: solo cambian
  /// los campos que no son null.
  ///
  /// `isCompleted: true` marca la serie como hecha y fija `completedAt` =
  /// ahora (si ya estaba completada conserva su `completedAt` original);
  /// `isCompleted: false` la devuelve a borrador con `completedAt` = null.
  Future<void> updateSetFields(
    String setId, {
    double? weightKg,
    int? reps,
    bool? isWarmup,
    bool? isCompleted,
  }) async {
    if (weightKg == null &&
        reps == null &&
        isWarmup == null &&
        isCompleted == null) {
      return;
    }
    await _db.transaction(() async {
      final now = _clock();
      var completedAt = const Value<DateTime?>.absent();
      if (isCompleted == false) {
        completedAt = const Value(null);
      } else if (isCompleted == true) {
        final current = await (_db.select(_db.loggedSets)
              ..where((t) => t.id.equals(setId)))
            .getSingleOrNull();
        if (current == null) return;
        if (!current.isCompleted || current.completedAt == null) {
          completedAt = Value(now);
        }
      }
      await (_db.update(_db.loggedSets)..where((t) => t.id.equals(setId)))
          .write(
        LoggedSetsCompanion(
          weightKg: weightKg == null ? const Value.absent() : Value(weightKg),
          reps: reps == null ? const Value.absent() : Value(reps),
          isWarmup: isWarmup == null ? const Value.absent() : Value(isWarmup),
          isCompleted:
              isCompleted == null ? const Value.absent() : Value(isCompleted),
          completedAt: completedAt,
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Guarda el esfuerzo de una serie como RPE (RIR = 10 − RPE); null lo
  /// borra.
  Future<void> updateSetRpe(String setId, double? rpe) async {
    await (_db.update(_db.loggedSets)..where((t) => t.id.equals(setId)))
        .write(
      LoggedSetsCompanion(rpe: Value(rpe), updatedAt: Value(_clock())),
    );
  }

  /// Objetivo de la doble progresión para un ejercicio de rutina, según la
  /// última sesión terminada con él (null si nunca se ha hecho).
  Future<ProgressionSuggestion?> suggestionFor(
    RoutineExerciseRow routineExercise, {
    String? excludingSessionId,
    IncrementResolver? incrementKgFor,
  }) async {
    final previous = await _previousWorkingSets(
      routineExercise.exerciseId,
      excludingSessionId: excludingSessionId,
    );
    return _suggestion(routineExercise, previous, incrementKgFor);
  }

  // ─── Internos ──────────────────────────────────────────────────────────

  Future<ProgressionSuggestion?> _suggestion(
    RoutineExerciseRow re,
    List<LoggedSetRow> previous,
    IncrementResolver? incrementKgFor,
  ) async {
    if (previous.isEmpty) return null;
    final exercise = await (_db.select(_db.exercises)
          ..where((t) => t.id.equals(re.exerciseId)))
        .getSingleOrNull();
    final increment = exercise == null
        ? defaultIncrementKg(null)
        : (incrementKgFor ?? _defaultIncrement)(exercise);
    return suggestProgression(
      previous: progressionSetsOf(previous),
      repsMin: re.targetRepsMin,
      repsMax: re.targetRepsMax,
      incrementKg: increment,
    );
  }

  /// Series borrador de un ejercicio de rutina: `targetSets` series con el
  /// objetivo de la doble progresión (o lo de la última vez, o 0 kg ×
  /// `targetRepsMin` si nunca se ha hecho).
  Future<void> _insertRoutineDrafts({
    required String loggedExerciseId,
    required RoutineExerciseRow routineExercise,
    required String excludingSessionId,
    required IncrementResolver? incrementKgFor,
    required DateTime now,
  }) async {
    final re = routineExercise;
    final previous = await _previousWorkingSets(
      re.exerciseId,
      excludingSessionId: excludingSessionId,
    );
    final suggestion = await _suggestion(re, previous, incrementKgFor);
    final count = math.max(0, re.targetSets);
    for (var s = 0; s < count; s++) {
      final target = suggestion?.targetFor(s);
      final source =
          previous.isEmpty ? null : previous[math.min(s, previous.length - 1)];
      await _insertSet(
        loggedExerciseId: loggedExerciseId,
        setNumber: s + 1,
        weightKg: target?.weightKg ?? source?.weightKg ?? 0,
        reps: target?.reps ?? source?.reps ?? re.targetRepsMin,
        isCompleted: false,
        now: now,
      );
    }
  }

  /// El ejercicio de la rutina de la que viene la sesión, si lo incluye.
  Future<RoutineExerciseRow?> routineExerciseInSession(
    String sessionId,
    String exerciseId,
  ) async {
    final session = await (_db.select(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .getSingleOrNull();
    final dayId = session?.routineDayId;
    if (dayId == null) return null;
    return (_db.select(_db.routineExercises)
          ..where((t) =>
              t.routineDayId.equals(dayId) &
              t.exerciseId.equals(exerciseId) &
              t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.orderInDay)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<String> _insertSet({
    required String loggedExerciseId,
    required int setNumber,
    required double weightKg,
    required int reps,
    required DateTime now,
    double? rpe,
    bool isWarmup = false,
    bool isCompleted = true,
  }) async {
    final id = _idGenerator();
    await _db.into(_db.loggedSets).insert(
          LoggedSetsCompanion.insert(
            id: id,
            loggedExerciseId: loggedExerciseId,
            setNumber: setNumber,
            weightKg: weightKg,
            reps: reps,
            rpe: Value(rpe),
            isWarmup: Value(isWarmup),
            isCompleted: Value(isCompleted),
            completedAt: Value(isCompleted ? now : null),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  /// Renumera a 1..n las series vivas del ejercicio registrado (respetando
  /// su orden actual). Devuelve cuántas quedan.
  Future<int> _renumberSets(String loggedExerciseId, DateTime now) async {
    final remaining = await (_db.select(_db.loggedSets)
          ..where((t) =>
              t.loggedExerciseId.equals(loggedExerciseId) &
              t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.setNumber),
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
    for (var i = 0; i < remaining.length; i++) {
      if (remaining[i].setNumber == i + 1) continue;
      await (_db.update(_db.loggedSets)
            ..where((t) => t.id.equals(remaining[i].id)))
          .write(
        LoggedSetsCompanion(setNumber: Value(i + 1), updatedAt: Value(now)),
      );
    }
    return remaining.length;
  }

  /// Series de trabajo completadas de la última sesión terminada en la que
  /// se hizo [exerciseId] (vacía si nunca).
  Future<List<LoggedSetRow>> _previousWorkingSets(
    String exerciseId, {
    String? excludingSessionId,
  }) async {
    final previous = await findPreviousPerformance(
      _db,
      exerciseId: exerciseId,
      excludingSessionId: excludingSessionId,
      workingOnly: true,
    );
    return previous?.sets ?? const <LoggedSetRow>[];
  }
}
