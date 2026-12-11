import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/progression.dart';
import '../../history/data/history_models.dart';
import '../../history/providers/history_providers.dart';
import '../../routines/data/routine_models.dart';
import '../../routines/providers/routine_providers.dart';
import 'rest_timer_provider.dart';
import 'workout_providers.dart';

/// La rutina que toca hoy: la primera (en el orden de la lista) que no
/// se ha hecho nunca o, si todas se han hecho, la que lleva más tiempo
/// sin hacerse. Así una rotación tipo empuje / tirón / pierna avanza
/// sola. null si no hay rutinas.
RoutineWithExercises? pickNextRoutine(
  List<RoutineWithExercises> routines,
  Map<String, DateTime> lastDoneByDayId,
) {
  RoutineWithExercises? best;
  DateTime? bestAt;
  for (final r in routines) {
    final at = r.dayId == null ? null : lastDoneByDayId[r.dayId];
    if (at == null) return r;
    if (bestAt == null || at.isBefore(bestAt)) {
      best = r;
      bestAt = at;
    }
  }
  return best;
}

/// Último inicio de sesión terminada por día de rutina.
Map<String, DateTime> lastDoneByRoutineDay(List<SessionSummary> sessions) {
  final last = <String, DateTime>{};
  for (final s in sessions) {
    final day = s.session.routineDayId;
    if (day == null) continue;
    final at = s.session.startedAt;
    final prev = last[day];
    if (prev == null || at.isAfter(prev)) last[day] = at;
  }
  return last;
}

final nextRoutineProvider =
    Provider<AsyncValue<RoutineWithExercises?>>((ref) {
  final routines = ref.watch(routinesProvider);
  final sessions =
      ref.watch(sessionSummariesProvider).valueOrNull ?? const [];
  return routines.whenData(
    (list) => pickNextRoutine(list, lastDoneByRoutineDay(sessions)),
  );
});

/// Un ejercicio del plan de hoy con su objetivo de doble progresión
/// (null si nunca se ha hecho).
class PlannedExercise {
  const PlannedExercise({
    required this.exerciseId,
    required this.name,
    required this.sets,
    required this.repsMin,
    required this.repsMax,
    this.suggestion,
  });

  final String exerciseId;
  final String name;
  final int sets;
  final int repsMin;
  final int repsMax;
  final ProgressionSuggestion? suggestion;

  /// Peso de hoy si todas las series lo comparten (null si nunca se ha
  /// hecho, en pirámides o sin carga).
  double? get weightKg => suggestion?.uniformWeightKg;

  /// Se hizo sin carga la última vez (dominadas, fondos…).
  bool get isBodyweight =>
      suggestion != null &&
      suggestion!.targets.every((t) => t.weightKg <= 0);
}

/// Plan de una rutina para hoy: cada ejercicio con su objetivo. Se
/// recalcula al terminar una sesión o al cambiar el salto de peso.
final routinePlanProvider = FutureProvider.autoDispose
    .family<List<PlannedExercise>, String>((ref, routineId) async {
  ref.watch(sessionSummariesProvider);
  final increment = ref.watch(incrementResolverProvider);
  final repo = ref.watch(workoutRepositoryProvider);
  final routines = await ref.watch(routinesProvider.future);
  final routine =
      routines.where((r) => r.routine.id == routineId).firstOrNull;
  if (routine == null) return const [];
  return [
    for (final e in routine.exercises)
      PlannedExercise(
        exerciseId: e.exercise.id,
        name: e.exercise.name,
        sets: e.routineExercise.targetSets,
        repsMin: e.routineExercise.targetRepsMin,
        repsMax: e.routineExercise.targetRepsMax,
        suggestion: await repo.suggestionFor(
          e.routineExercise,
          incrementKgFor: increment,
        ),
      ),
  ];
});

/// Empieza a entrenar: la rutina indicada o, sin rutina, un entreno libre.
Future<void> startTraining(
  WidgetRef ref, {
  RoutineWithExercises? routine,
}) async {
  ref.read(restTimerProvider.notifier).skip();
  final repo = ref.read(workoutRepositoryProvider);
  if (routine == null) {
    await repo.startSession();
    return;
  }
  await repo.startSessionFromRoutine(
    routine.routine.id,
    incrementKgFor: ref.read(incrementResolverProvider),
  );
}
