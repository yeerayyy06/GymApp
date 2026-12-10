import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/seed.dart';
import '../../../core/domain/progression.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/id_provider.dart';
import '../../../core/providers/settings_providers.dart';
import '../../../core/services/settings_service.dart';
import '../../routines/providers/routine_providers.dart';
import '../data/workout_repository.dart';
import 'rest_timer_provider.dart';

final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  return WorkoutRepository(
    database: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final bootstrapProvider = FutureProvider<void>((ref) async {
  await seedExercisesIfEmpty(
    db: ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final exercisesProvider = StreamProvider<List<ExerciseRow>>((ref) {
  return ref.watch(workoutRepositoryProvider).watchExercises();
});

final activeSessionProvider =
    StreamProvider<WorkoutSessionRow?>((ref) {
  return ref.watch(workoutRepositoryProvider).watchActiveSession();
});

final loggedExercisesProvider = StreamProvider.family<
    List<LoggedExerciseWithDetails>, String>((ref, sessionId) {
  return ref.watch(workoutRepositoryProvider).watchLoggedExercises(sessionId);
});

/// Todas las series vivas (completadas y borradores) de un ejercicio
/// registrado. Familia por `loggedExerciseId`.
final setsProvider =
    StreamProvider.family<List<LoggedSetRow>, String>((ref, loggedExerciseId) {
  return ref.watch(workoutRepositoryProvider).watchSets(loggedExerciseId);
});

/// Totales en vivo de una sesión (series completadas, volumen, ejercicios).
/// Familia por `sessionId`.
final sessionLiveStatsProvider =
    StreamProvider.family<SessionLiveStats, String>((ref, sessionId) {
  return ref
      .watch(workoutRepositoryProvider)
      .watchSessionLiveStats(sessionId);
});

/// Salto de peso de cada ejercicio según los ajustes (el elegido a mano o
/// el de su material), para la doble progresión.
final incrementResolverProvider = Provider<IncrementResolver>((ref) {
  final s = ref.watch(
    settingsProvider.select(
      (s) => (custom: s.exerciseIncrementGrams, unit: s.weightUnit),
    ),
  );
  return (exercise) => resolveIncrementKg(
    customGrams: s.custom[exercise.id],
    equipment: exercise.equipment,
    unit: s.unit,
  );
});

/// Objetivo de la doble progresión de un ejercicio en una sesión: null si
/// la sesión no viene de una rutina que lo incluya o si nunca se ha hecho.
final progressionSuggestionProvider = FutureProvider.autoDispose
    .family<ProgressionSuggestion?, ({String sessionId, String exerciseId})>((
      ref,
      args,
    ) async {
      final repo = ref.watch(workoutRepositoryProvider);
      final increment = ref.watch(incrementResolverProvider);
      final routineExercise = await repo.routineExerciseInSession(
        args.sessionId,
        args.exerciseId,
      );
      if (routineExercise == null) return null;
      return repo.suggestionFor(
        routineExercise,
        excludingSessionId: args.sessionId,
        incrementKgFor: increment,
      );
    });

/// Series cuya pregunta de RIR se ha cerrado sin contestar (solo en esta
/// apertura de la app).
final dismissedRirPromptsProvider = StateProvider<Set<String>>((_) => {});

/// ¿Hay que mantener la pantalla encendida ahora? Según el ajuste: durante
/// el descanso o durante todo el entreno.
final keepScreenOnProvider = Provider<bool>((ref) {
  final mode = ref.watch(settingsProvider.select((s) => s.screenAwake));
  final resting = ref.watch(restTimerProvider.select((t) => t != null));
  final training = ref.watch(
    activeSessionProvider.select((s) => s.valueOrNull != null),
  );
  return mode.keepsScreenOn(resting: resting, training: training);
});

/// Nota que la rutina tiene para este ejercicio (Rutinas › editar), si la
/// sesión viene de una rutina que lo incluye.
final routineNoteProvider = FutureProvider.autoDispose
    .family<String?, ({String sessionId, String exerciseId})>((ref, args) async {
  // Al editar la rutina con la sesión abierta, se vuelve a leer.
  ref.watch(routinesProvider);
  final routineExercise = await ref
      .watch(workoutRepositoryProvider)
      .routineExerciseInSession(args.sessionId, args.exerciseId);
  final note = routineExercise?.notes?.trim();
  return note == null || note.isEmpty ? null : note;
});
