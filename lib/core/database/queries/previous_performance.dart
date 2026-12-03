import 'package:drift/drift.dart';

import '../app_database.dart';

/// Series completadas de un ejercicio en una sesión anterior.
class PreviousPerformance {
  const PreviousPerformance({required this.session, required this.sets});

  final WorkoutSessionRow session;

  /// Series completadas (y no borradas) del ejercicio en [session], en orden
  /// (`orderInSession`, `setNumber`). Si el ejercicio aparece varias veces en
  /// la sesión se concatenan.
  final List<LoggedSetRow> sets;
}

/// Busca la última sesión TERMINADA (y no borrada) en la que [exerciseId]
/// tenga alguna serie completada y devuelve esas series completadas.
///
/// - [workingOnly]: ignora las series de calentamiento, tanto para elegir la
///   sesión como en el resultado.
/// - [excludingSessionId]: sesión a ignorar (normalmente la activa).
///
/// Devuelve null si no hay ninguna sesión así.
Future<PreviousPerformance?> findPreviousPerformance(
  AppDatabase db, {
  required String exerciseId,
  String? excludingSessionId,
  bool workingOnly = false,
}) async {
  final sessions = db.workoutSessions;
  final loggedExercises = db.loggedExercises;
  final loggedSets = db.loggedSets;

  Expression<bool> setFilter = loggedSets.deletedAt.isNull() &
      loggedSets.isCompleted.equals(true);
  if (workingOnly) setFilter = setFilter & loggedSets.isWarmup.equals(false);

  Expression<bool> baseFilter = loggedExercises.exerciseId.equals(exerciseId) &
      loggedExercises.deletedAt.isNull() &
      sessions.deletedAt.isNull() &
      sessions.endedAt.isNotNull() &
      setFilter;
  if (excludingSessionId != null) {
    baseFilter = baseFilter & sessions.id.equals(excludingSessionId).not();
  }

  final latestQuery = db.select(sessions).join([
    innerJoin(loggedExercises, loggedExercises.sessionId.equalsExp(sessions.id)),
    innerJoin(
      loggedSets,
      loggedSets.loggedExerciseId.equalsExp(loggedExercises.id),
    ),
  ])
    ..where(baseFilter)
    ..orderBy([
      OrderingTerm.desc(sessions.startedAt),
      OrderingTerm.desc(sessions.id),
    ])
    ..limit(1);
  final latest = await latestQuery.getSingleOrNull();
  if (latest == null) return null;
  final session = latest.readTable(sessions);

  final setsQuery = db.select(loggedSets).join([
    innerJoin(
      loggedExercises,
      loggedExercises.id.equalsExp(loggedSets.loggedExerciseId),
    ),
  ])
    ..where(
      loggedExercises.sessionId.equals(session.id) &
          loggedExercises.exerciseId.equals(exerciseId) &
          loggedExercises.deletedAt.isNull() &
          setFilter,
    )
    ..orderBy([
      OrderingTerm.asc(loggedExercises.orderInSession),
      OrderingTerm.asc(loggedSets.setNumber),
    ]);
  final rows = await setsQuery.get();
  return PreviousPerformance(
    session: session,
    sets: rows.map((r) => r.readTable(loggedSets)).toList(growable: false),
  );
}
