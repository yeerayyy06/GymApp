import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/queries/previous_performance.dart';
import '../../../core/domain/muscle_group.dart';
import '../../../core/domain/pr.dart';
import '../../../core/domain/set_metrics.dart';
import '../../../core/domain/year_review.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/one_rep_max.dart';
import 'history_models.dart';

/// Consultas de historial, estadísticas y récords.
///
/// Todas cuentan SOLO series completadas (`isCompleted = true`) y no
/// borradas: las series borrador de la sesión activa no existen para el
/// historial. El volumen es siempre el de series completadas que no son de
/// calentamiento ([LoggedSetMetrics.workingVolumeKg]).
class HistoryRepository {
  HistoryRepository({
    required AppDatabase database,
    required Clock clock,
  })  : _db = database,
        _clock = clock;

  final AppDatabase _db;
  final Clock _clock;

  /// Condición de "serie que cuenta" para las uniones con `LoggedSets`.
  Expression<bool> get _liveCompletedSet =>
      _db.loggedSets.deletedAt.isNull() &
      _db.loggedSets.isCompleted.equals(true);

  Stream<List<SessionSummary>> watchSessionSummaries() {
    final sessions = _db.workoutSessions;
    final loggedExercises = _db.loggedExercises;
    final exercises = _db.exercises;
    final loggedSets = _db.loggedSets;

    final query = _db.select(sessions).join([
      leftOuterJoin(
        loggedExercises,
        loggedExercises.sessionId.equalsExp(sessions.id) &
            loggedExercises.deletedAt.isNull(),
      ),
      leftOuterJoin(
        exercises,
        exercises.id.equalsExp(loggedExercises.exerciseId),
      ),
      leftOuterJoin(
        loggedSets,
        loggedSets.loggedExerciseId.equalsExp(loggedExercises.id) &
            _liveCompletedSet,
      ),
    ])
      ..where(sessions.endedAt.isNotNull() & sessions.deletedAt.isNull())
      ..orderBy([
        OrderingTerm.desc(sessions.startedAt),
        OrderingTerm.asc(loggedExercises.orderInSession),
        OrderingTerm.asc(loggedSets.setNumber),
      ]);

    return query.watch().map((rows) {
      final accs = <String, _SessionAcc>{};
      for (final row in rows) {
        final session = row.readTable(sessions);
        final acc = accs.putIfAbsent(session.id, () => _SessionAcc(session));
        final logged = row.readTableOrNull(loggedExercises);
        final exercise = row.readTableOrNull(exercises);
        final set = row.readTableOrNull(loggedSets);
        if (logged != null && exercise != null) {
          acc.exerciseOrder.putIfAbsent(logged.id, () => exercise.name);
          acc.loggedToName.putIfAbsent(logged.id, () => exercise.name);
          acc.muscleGroups.addAll(exercise.primaryMuscles);
        }
        if (set != null && logged != null && acc.seenSetIds.add(set.id)) {
          acc.totalSets++;
          acc.totalVolumeKg += set.workingVolumeKg;
          acc.setCountByLogged[logged.id] =
              (acc.setCountByLogged[logged.id] ?? 0) + 1;
        }
      }
      return accs.values.map((a) => a.build()).toList(growable: false);
    });
  }

  Stream<HistoryStats> watchHistoryStats() {
    final sessions = _db.workoutSessions;
    final loggedExercises = _db.loggedExercises;
    final loggedSets = _db.loggedSets;

    final query = _db.select(sessions).join([
      leftOuterJoin(
        loggedExercises,
        loggedExercises.sessionId.equalsExp(sessions.id) &
            loggedExercises.deletedAt.isNull(),
      ),
      leftOuterJoin(
        loggedSets,
        loggedSets.loggedExerciseId.equalsExp(loggedExercises.id) &
            _liveCompletedSet,
      ),
    ])
      ..where(sessions.endedAt.isNotNull() & sessions.deletedAt.isNull());

    return query.watch().map((rows) {
      final now = _clock();
      final weekStart = startOfWeek(now);
      final monthStart = startOfMonth(now);
      final sessionIds = <String>{};
      final sessionsThisWeek = <String>{};
      final sessionsThisMonth = <String>{};
      final countedSetIds = <String>{};
      var totalVolume = 0.0;
      var totalSets = 0;

      for (final row in rows) {
        final session = row.readTable(sessions);
        sessionIds.add(session.id);
        if (!session.startedAt.isBefore(weekStart)) {
          sessionsThisWeek.add(session.id);
        }
        if (!session.startedAt.isBefore(monthStart)) {
          sessionsThisMonth.add(session.id);
        }
        final set = row.readTableOrNull(loggedSets);
        if (set != null && countedSetIds.add(set.id)) {
          totalSets++;
          totalVolume += set.workingVolumeKg;
        }
      }

      return HistoryStats(
        totalSessions: sessionIds.length,
        sessionsThisWeek: sessionsThisWeek.length,
        sessionsThisMonth: sessionsThisMonth.length,
        totalVolumeKg: totalVolume,
        totalSets: totalSets,
      );
    });
  }

  /// Detalle de una sesión con sus series COMPLETADAS.
  Stream<SessionDetail?> watchSessionDetail(String sessionId) {
    final sessions = _db.workoutSessions;
    final loggedExercises = _db.loggedExercises;
    final exercises = _db.exercises;
    final loggedSets = _db.loggedSets;

    final query = _db.select(sessions).join([
      leftOuterJoin(
        loggedExercises,
        loggedExercises.sessionId.equalsExp(sessions.id) &
            loggedExercises.deletedAt.isNull(),
      ),
      leftOuterJoin(
        exercises,
        exercises.id.equalsExp(loggedExercises.exerciseId),
      ),
      leftOuterJoin(
        loggedSets,
        loggedSets.loggedExerciseId.equalsExp(loggedExercises.id) &
            _liveCompletedSet,
      ),
    ])
      ..where(sessions.id.equals(sessionId) & sessions.deletedAt.isNull())
      ..orderBy([
        OrderingTerm.asc(loggedExercises.orderInSession),
        OrderingTerm.asc(loggedSets.setNumber),
      ]);

    return query.watch().map((rows) {
      if (rows.isEmpty) return null;
      final session = rows.first.readTable(sessions);
      final orderedLogged = <String, _LoggedAcc>{};
      for (final row in rows) {
        final logged = row.readTableOrNull(loggedExercises);
        final exercise = row.readTableOrNull(exercises);
        if (logged == null || exercise == null) continue;
        final acc = orderedLogged.putIfAbsent(
          logged.id,
          () => _LoggedAcc(logged: logged, exercise: exercise),
        );
        final set = row.readTableOrNull(loggedSets);
        if (set != null && acc.seenSetIds.add(set.id)) {
          acc.sets.add(set);
          acc.volumeKg += set.workingVolumeKg;
        }
      }
      final exercisesList = orderedLogged.values
          .map(
            (a) => LoggedExerciseDetail(
              logged: a.logged,
              exercise: a.exercise,
              sets: a.sets,
              exerciseVolumeKg: a.volumeKg,
            ),
          )
          .toList(growable: false);
      final totalSets = exercisesList.fold<int>(
        0,
        (sum, e) => sum + e.sets.length,
      );
      final totalVolume = exercisesList.fold<double>(
        0,
        (sum, e) => sum + e.exerciseVolumeKg,
      );
      final endedAt = session.endedAt ?? session.startedAt;
      return SessionDetail(
        session: session,
        duration: endedAt.difference(session.startedAt),
        totalSets: totalSets,
        totalVolumeKg: totalVolume,
        exercises: exercisesList,
      );
    });
  }

  /// Mejores marcas de todos los tiempos por ejercicio (series de trabajo
  /// completadas, incluida la sesión activa). Para marcar QUÉ serie batió
  /// un récord usa [watchPrEvents].
  Stream<Map<String, ExercisePRs>> watchAllTimePRs() {
    final loggedExercises = _db.loggedExercises;
    final loggedSets = _db.loggedSets;
    final sessions = _db.workoutSessions;

    final query = _db.select(loggedSets).join([
      innerJoin(
        loggedExercises,
        loggedExercises.id.equalsExp(loggedSets.loggedExerciseId),
      ),
      innerJoin(sessions, sessions.id.equalsExp(loggedExercises.sessionId)),
    ])
      ..where(
        _liveCompletedSet &
            loggedSets.isWarmup.equals(false) &
            loggedExercises.deletedAt.isNull() &
            sessions.deletedAt.isNull(),
      );

    return query.watch().map((rows) {
      final byExercise = <String, ExercisePRs>{};
      for (final row in rows) {
        final set = row.readTable(loggedSets);
        final logged = row.readTable(loggedExercises);
        byExercise[logged.exerciseId] =
            _mergePRs(byExercise[logged.exerciseId], set);
      }
      return byExercise;
    });
  }

  Stream<ExerciseHistory?> watchExerciseHistory(String exerciseId) {
    final exercises = _db.exercises;
    final loggedExercises = _db.loggedExercises;
    final loggedSets = _db.loggedSets;
    final sessions = _db.workoutSessions;

    final query = _db.select(loggedSets).join([
      innerJoin(
        loggedExercises,
        loggedExercises.id.equalsExp(loggedSets.loggedExerciseId),
      ),
      innerJoin(sessions, sessions.id.equalsExp(loggedExercises.sessionId)),
      innerJoin(exercises, exercises.id.equalsExp(loggedExercises.exerciseId)),
    ])
      ..where(
        loggedExercises.exerciseId.equals(exerciseId) &
            _liveCompletedSet &
            loggedExercises.deletedAt.isNull() &
            sessions.deletedAt.isNull() &
            sessions.endedAt.isNotNull(),
      )
      ..orderBy([
        OrderingTerm.desc(sessions.startedAt),
        OrderingTerm.desc(sessions.id),
        OrderingTerm.asc(loggedExercises.orderInSession),
        OrderingTerm.asc(loggedSets.setNumber),
      ]);

    final exerciseLookupQuery = _db.select(exercises)
      ..where((t) => t.id.equals(exerciseId));

    return query.watch().asyncMap((rows) async {
      final exercise = await exerciseLookupQuery.getSingleOrNull();
      if (exercise == null) return null;
      final entries = <String, _ExerciseEntryAcc>{};
      ExercisePRs? prs;
      var totalSets = 0;
      for (final row in rows) {
        final session = row.readTable(sessions);
        final set = row.readTable(loggedSets);
        final acc = entries.putIfAbsent(
          session.id,
          () => _ExerciseEntryAcc(session),
        );
        acc.sets.add(set);
        totalSets++;
        if (set.isWarmup) continue;
        prs = _mergePRs(prs, set);
      }
      return ExerciseHistory(
        exercise: exercise,
        entries: entries.values
            .map(
              (a) => ExerciseSessionEntry(session: a.session, sets: a.sets),
            )
            .toList(growable: false),
        prs: prs,
        totalSets: totalSets,
      );
    });
  }

  /// Volumen por grupo muscular primario en los últimos [days] días de
  /// calendario (series de trabajo completadas; incluye la sesión activa).
  Stream<Map<MuscleGroup, double>> watchVolumeByMuscleGroup({int days = 7}) {
    final sessions = _db.workoutSessions;
    final loggedExercises = _db.loggedExercises;
    final loggedSets = _db.loggedSets;
    final exercises = _db.exercises;

    final cutoff = addDays(_clock(), -days);

    final query = _db.select(loggedSets).join([
      innerJoin(
        loggedExercises,
        loggedExercises.id.equalsExp(loggedSets.loggedExerciseId),
      ),
      innerJoin(
        sessions,
        sessions.id.equalsExp(loggedExercises.sessionId),
      ),
      innerJoin(
        exercises,
        exercises.id.equalsExp(loggedExercises.exerciseId),
      ),
    ])
      ..where(
        _liveCompletedSet &
            loggedExercises.deletedAt.isNull() &
            sessions.deletedAt.isNull() &
            loggedSets.isWarmup.equals(false) &
            sessions.startedAt.isBiggerThanValue(cutoff),
      );

    return query.watch().map((rows) {
      final result = <MuscleGroup, double>{};
      for (final row in rows) {
        final set = row.readTable(loggedSets);
        final exercise = row.readTable(exercises);
        final volume = set.workingVolumeKg;
        for (final muscle in exercise.primaryMuscles) {
          result[muscle] = (result[muscle] ?? 0) + volume;
        }
      }
      return result;
    });
  }

  /// Series COMPLETADAS (calentamiento incluido) de la última sesión
  /// terminada, distinta de [excludingSessionId], en la que [exerciseId]
  /// tiene alguna serie completada. Devuelve null si no hay ninguna.
  Future<({DateTime sessionStartedAt, List<LoggedSetRow> sets})?>
      getPreviousExerciseSets({
    required String exerciseId,
    String? excludingSessionId,
  }) async {
    final previous = await findPreviousPerformance(
      _db,
      exerciseId: exerciseId,
      excludingSessionId: excludingSessionId,
    );
    if (previous == null) return null;
    return (
      sessionStartedAt: previous.session.startedAt,
      sets: previous.sets,
    );
  }

  /// Ejercicios cerca de batir su PR de peso: filtra los que se han
  /// entrenado en los últimos [recentDays] días y cuyo peso máximo
  /// reciente está al menos al [minRatio] del PR all-time (sin haberlo
  /// igualado todavía). Solo series de trabajo completadas.
  Stream<List<NearPR>> watchExercisesNearPR({
    int recentDays = 21,
    double minRatio = 0.92,
    int limit = 4,
  }) {
    final sessions = _db.workoutSessions;
    final loggedExercises = _db.loggedExercises;
    final loggedSets = _db.loggedSets;
    final exercises = _db.exercises;

    final cutoff = addDays(_clock(), -recentDays);

    final query = _db.select(loggedSets).join([
      innerJoin(loggedExercises,
          loggedExercises.id.equalsExp(loggedSets.loggedExerciseId)),
      innerJoin(sessions, sessions.id.equalsExp(loggedExercises.sessionId)),
      innerJoin(
          exercises, exercises.id.equalsExp(loggedExercises.exerciseId)),
    ])
      ..where(
        _liveCompletedSet &
            loggedExercises.deletedAt.isNull() &
            sessions.deletedAt.isNull() &
            loggedSets.isWarmup.equals(false),
      );

    return query.watch().map((rows) {
      final allTimeBest = <String, double>{};
      final recentBest =
          <String, ({double kg, int reps, DateTime when})>{};
      final exById = <String, ExerciseRow>{};

      for (final row in rows) {
        final set = row.readTable(loggedSets);
        final session = row.readTable(sessions);
        final ex = row.readTable(exercises);
        exById[ex.id] = ex;

        if (set.weightKg > (allTimeBest[ex.id] ?? 0)) {
          allTimeBest[ex.id] = set.weightKg;
        }
        if (session.startedAt.isAfter(cutoff)) {
          final cur = recentBest[ex.id];
          if (cur == null || set.weightKg > cur.kg) {
            recentBest[ex.id] = (
              kg: set.weightKg,
              reps: set.reps,
              when: session.startedAt,
            );
          }
        }
      }

      final candidates = <NearPR>[];
      for (final entry in recentBest.entries) {
        final exId = entry.key;
        final best = allTimeBest[exId] ?? 0;
        final last = entry.value.kg;
        if (best <= 0 || last >= best) continue;
        final ratio = last / best;
        if (ratio < minRatio) continue;
        candidates.add(NearPR(
          exercise: exById[exId]!,
          bestKg: best,
          lastKg: last,
          lastReps: entry.value.reps,
          gapKg: best - last,
        ));
      }
      candidates.sort((a, b) => a.gapKg.compareTo(b.gapKg));
      if (candidates.length > limit) {
        return candidates.sublist(0, limit);
      }
      return candidates;
    });
  }

  // ─── Récords (PR) ──────────────────────────────────────────────────────

  /// Series que batieron un récord en su momento: `setId → {PrKind}`.
  /// Reglas en [computePrEvents] (sin récords en la primera sesión de cada
  /// ejercicio; cada serie compite con todas las anteriores, también las de
  /// su propia sesión). Incluye la sesión activa.
  Stream<Map<String, Set<PrKind>>> watchPrEvents() {
    return _prSetsQuery().watch().map(
          (rows) => computePrEvents(rows.map(_toPrRecord)),
        );
  }

  /// Récords que bate la serie [setId] con las mismas reglas que
  /// [watchPrEvents]. Pensado para celebrar justo después de marcarla como
  /// completada. Vacío si no bate nada, no existe o no está completada.
  Future<Set<PrKind>> prKindsForSet(String setId) async {
    final owner = await (_db.select(_db.loggedSets).join([
      innerJoin(
        _db.loggedExercises,
        _db.loggedExercises.id.equalsExp(_db.loggedSets.loggedExerciseId),
      ),
    ])
          ..where(_db.loggedSets.id.equals(setId)))
        .getSingleOrNull();
    if (owner == null) return const <PrKind>{};
    final exerciseId = owner.readTable(_db.loggedExercises).exerciseId;
    final rows = await _prSetsQuery(exerciseId: exerciseId).get();
    return computePrEvents(rows.map(_toPrRecord))[setId] ?? const <PrKind>{};
  }

  /// Series de trabajo completadas de sesiones TERMINADAS, con si batieron
  /// un récord (mismas reglas que [watchPrEvents]): la base del resumen del
  /// año.
  Stream<List<ReviewSet>> watchReviewSets() {
    return _prSetsQuery(includeExercise: true).watch().map((rows) {
      final prs = computePrEvents(rows.map(_toPrRecord));
      return [
        for (final row in rows)
          if (row.readTable(_db.workoutSessions) case final session
              when session.endedAt != null)
            () {
              final set = row.readTable(_db.loggedSets);
              final exercise = row.readTable(_db.exercises);
              return ReviewSet(
                sessionId: session.id,
                sessionStart: session.startedAt,
                sessionEnd: session.endedAt!,
                exerciseId: exercise.id,
                exerciseName: exercise.name,
                weightKg: set.weightKg,
                reps: set.reps,
                primaryMuscles: exercise.primaryMuscles,
                isPr: prs.containsKey(set.id),
              );
            }(),
      ];
    });
  }

  /// Últimos récords de sesiones TERMINADAS, más recientes primero, con las
  /// mismas reglas que [watchPrEvents].
  Stream<List<PrEvent>> watchRecentPRs({int limit = 10}) {
    final exercises = _db.exercises;
    final query = _prSetsQuery(includeExercise: true);

    return query.watch().map((rows) {
      final records = <PrSetRecord>[];
      final byId = <String, ({LoggedSetRow set, WorkoutSessionRow session,
          ExerciseRow exercise, PrSetRecord record})>{};
      for (final row in rows) {
        final record = _toPrRecord(row);
        records.add(record);
        byId[record.setId] = (
          set: row.readTable(_db.loggedSets),
          session: row.readTable(_db.workoutSessions),
          exercise: row.readTable(exercises),
          record: record,
        );
      }
      final prs = computePrEvents(records);
      final hits = [
        for (final entry in prs.entries)
          if (byId[entry.key]!.session.endedAt != null)
            (info: byId[entry.key]!, kinds: entry.value),
      ]..sort(
          (a, b) =>
              compareSetRecordsChronologically(b.info.record, a.info.record),
        );
      final events = hits
          .take(limit)
          .map(
            (h) => PrEvent(
              when: h.info.session.startedAt,
              exercise: h.info.exercise,
              weightKg: h.info.set.weightKg,
              reps: h.info.set.reps,
              est1RM: estimatedOneRepMax(
                weightKg: h.info.set.weightKg,
                reps: h.info.set.reps,
              ),
              isWeightPR: h.kinds.contains(PrKind.weight),
              is1RMPR: h.kinds.contains(PrKind.oneRm),
              sessionId: h.info.session.id,
              setId: h.info.set.id,
            ),
          )
          .toList(growable: false);
      return events;
    });
  }

  Future<void> deleteSession(String sessionId) async {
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

  Future<void> updateSessionNotes(String sessionId, String? notes) async {
    final now = _clock();
    final value = (notes == null || notes.trim().isEmpty)
        ? const Value<String?>(null)
        : Value<String?>(notes.trim());
    await (_db.update(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(
      WorkoutSessionsCompanion(
        notes: value,
        updatedAt: Value(now),
      ),
    );
  }

  // ─── Internos ──────────────────────────────────────────────────────────

  /// Series candidatas a récord: de trabajo, completadas y vivas (serie,
  /// ejercicio registrado y sesión), de cualquier sesión (terminada o
  /// activa). El filtrado definitivo lo repite [computePrEvents].
  JoinedSelectStatement<HasResultSet, dynamic> _prSetsQuery({
    String? exerciseId,
    bool includeExercise = false,
  }) {
    final loggedSets = _db.loggedSets;
    final loggedExercises = _db.loggedExercises;
    final sessions = _db.workoutSessions;

    Expression<bool> filter = _liveCompletedSet &
        loggedSets.isWarmup.equals(false) &
        loggedExercises.deletedAt.isNull() &
        sessions.deletedAt.isNull();
    if (exerciseId != null) {
      filter = filter & loggedExercises.exerciseId.equals(exerciseId);
    }

    return _db.select(loggedSets).join([
      innerJoin(
        loggedExercises,
        loggedExercises.id.equalsExp(loggedSets.loggedExerciseId),
      ),
      innerJoin(sessions, sessions.id.equalsExp(loggedExercises.sessionId)),
      if (includeExercise)
        innerJoin(
          _db.exercises,
          _db.exercises.id.equalsExp(loggedExercises.exerciseId),
        ),
    ])
      ..where(filter);
  }

  PrSetRecord _toPrRecord(TypedResult row) {
    final set = row.readTable(_db.loggedSets);
    final logged = row.readTable(_db.loggedExercises);
    final session = row.readTable(_db.workoutSessions);
    return PrSetRecord(
      setId: set.id,
      exerciseId: logged.exerciseId,
      sessionId: session.id,
      sessionStartedAt: session.startedAt,
      orderInSession: logged.orderInSession,
      setNumber: set.setNumber,
      weightKg: set.weightKg,
      reps: set.reps,
      isWarmup: set.isWarmup,
      isCompleted: set.isCompleted,
      isDeleted: set.deletedAt != null ||
          logged.deletedAt != null ||
          session.deletedAt != null,
    );
  }

  static ExercisePRs _mergePRs(ExercisePRs? current, LoggedSetRow set) {
    final est1RM = estimatedOneRepMax(weightKg: set.weightKg, reps: set.reps);
    final volume = set.weightKg * set.reps;
    if (current == null) {
      return ExercisePRs(
        bestWeightKg: set.weightKg,
        bestEst1RMKg: est1RM,
        bestVolumeSetKg: volume,
      );
    }
    return ExercisePRs(
      bestWeightKg: math.max(current.bestWeightKg, set.weightKg),
      bestEst1RMKg: math.max(current.bestEst1RMKg, est1RM),
      bestVolumeSetKg: math.max(current.bestVolumeSetKg, volume),
    );
  }
}

class _SessionAcc {
  _SessionAcc(this.session);

  final WorkoutSessionRow session;
  final Map<String, String> exerciseOrder = {};
  /// Maps loggedExerciseId → set count (unique set ids only).
  final Map<String, int> setCountByLogged = {};
  /// Maps loggedExerciseId → exercise name (to build summaries).
  final Map<String, String> loggedToName = {};
  final Set<String> seenSetIds = <String>{};
  final Set<MuscleGroup> muscleGroups = <MuscleGroup>{};
  int totalSets = 0;
  double totalVolumeKg = 0;

  SessionSummary build() {
    final endedAt = session.endedAt ?? session.startedAt;
    final names = exerciseOrder.values.toList(growable: false);
    final summaries = loggedToName.entries
        .map(
          (e) => ExerciseSummaryLine(
            name: e.value,
            setCount: setCountByLogged[e.key] ?? 0,
          ),
        )
        .toList(growable: false);
    return SessionSummary(
      session: session,
      duration: endedAt.difference(session.startedAt),
      totalSets: totalSets,
      totalExercises: names.length,
      totalVolumeKg: totalVolumeKg,
      exerciseNames: names,
      exerciseSummaries: summaries,
      muscleGroups: muscleGroups,
    );
  }
}

class _LoggedAcc {
  _LoggedAcc({required this.logged, required this.exercise});

  final LoggedExerciseRow logged;
  final ExerciseRow exercise;
  final List<LoggedSetRow> sets = [];
  final Set<String> seenSetIds = <String>{};
  double volumeKg = 0;
}

class _ExerciseEntryAcc {
  _ExerciseEntryAcc(this.session);

  final WorkoutSessionRow session;
  final List<LoggedSetRow> sets = [];
}
