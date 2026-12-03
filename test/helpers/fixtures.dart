import 'package:drift/drift.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/domain/catalog_source.dart';
import 'package:gym_tracker/core/domain/muscle_group.dart';

import 'test_env.dart';

/// Inserciones directas en la base de datos para preparar historiales
/// exactos (sin pasar por la lógica de borradores de los repositorios).
class Fixtures {
  Fixtures(this.db, this.ids);

  final AppDatabase db;
  final SequentialIds ids;

  Future<String> exercise(
    String name, {
    List<MuscleGroup> primary = const [MuscleGroup.chest],
    DateTime? at,
    DateTime? deletedAt,
  }) async {
    final id = ids();
    final when = at ?? DateTime(2026, 1, 1);
    await db.into(db.exercises).insert(
          ExercisesCompanion.insert(
            id: id,
            name: name,
            primaryMuscles: primary,
            source: CatalogSource.user,
            createdAt: when,
            updatedAt: when,
            deletedAt: Value(deletedAt),
          ),
        );
    return id;
  }

  Future<String> session(
    DateTime startedAt, {
    bool ended = true,
    bool deleted = false,
    String? routineDayId,
    String? notes,
  }) async {
    final id = ids();
    final endedAt = startedAt.add(const Duration(hours: 1));
    await db.into(db.workoutSessions).insert(
          WorkoutSessionsCompanion.insert(
            id: id,
            startedAt: startedAt,
            endedAt: Value(ended ? endedAt : null),
            deletedAt: Value(deleted ? endedAt : null),
            routineDayId: Value(routineDayId),
            notes: Value(notes),
            createdAt: startedAt,
            updatedAt: endedAt,
          ),
        );
    return id;
  }

  Future<String> logged(
    String sessionId,
    String exerciseId, {
    int order = 0,
    bool deleted = false,
  }) async {
    final id = ids();
    final at = DateTime(2026, 1, 1);
    await db.into(db.loggedExercises).insert(
          LoggedExercisesCompanion.insert(
            id: id,
            sessionId: sessionId,
            exerciseId: exerciseId,
            orderInSession: order,
            createdAt: at,
            updatedAt: at,
            deletedAt: Value(deleted ? at : null),
          ),
        );
    return id;
  }

  Future<String> set(
    String loggedExerciseId,
    int setNumber,
    double kg,
    int reps, {
    bool warmup = false,
    bool completed = true,
    bool deleted = false,
    double? rpe,
    int? restSeconds,
  }) async {
    final id = ids();
    final at = DateTime(2026, 1, 1, 10);
    await db.into(db.loggedSets).insert(
          LoggedSetsCompanion.insert(
            id: id,
            loggedExerciseId: loggedExerciseId,
            setNumber: setNumber,
            weightKg: kg,
            reps: reps,
            rpe: Value(rpe),
            restSeconds: Value(restSeconds),
            isWarmup: Value(warmup),
            isCompleted: Value(completed),
            completedAt: Value(completed ? at : null),
            createdAt: at,
            updatedAt: at,
            deletedAt: Value(deleted ? at : null),
          ),
        );
    return id;
  }

  /// Sesión terminada con un ejercicio y sus series `[kg, reps]`.
  Future<({String session, String logged, List<String> sets})> workout(
    DateTime startedAt,
    String exerciseId,
    List<List<num>> sets, {
    List<List<num>> warmups = const [],
    bool ended = true,
    bool deleted = false,
  }) async {
    final s = await session(startedAt, ended: ended, deleted: deleted);
    final l = await logged(s, exerciseId);
    final setIds = <String>[];
    var n = 1;
    for (final w in warmups) {
      setIds.add(await set(l, n++, w[0].toDouble(), w[1].toInt(), warmup: true));
    }
    for (final w in sets) {
      setIds.add(await set(l, n++, w[0].toDouble(), w[1].toInt()));
    }
    return (session: s, logged: l, sets: setIds);
  }

  Future<List<LoggedSetRow>> liveSets(String loggedExerciseId) {
    return (db.select(db.loggedSets)
          ..where((t) =>
              t.loggedExerciseId.equals(loggedExerciseId) &
              t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
        .get();
  }

  Future<List<LoggedExerciseRow>> liveLogged(String sessionId) {
    return (db.select(db.loggedExercises)
          ..where(
              (t) => t.sessionId.equals(sessionId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.orderInSession)]))
        .get();
  }

  Future<WorkoutSessionRow> sessionRow(String id) {
    return (db.select(db.workoutSessions)..where((t) => t.id.equals(id)))
        .getSingle();
  }
}
