import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/providers/clock_provider.dart';
import 'package:gym_tracker/core/providers/database_provider.dart';
import 'package:gym_tracker/core/providers/id_provider.dart';
import 'package:gym_tracker/core/providers/settings_providers.dart';
import 'package:gym_tracker/features/routines/data/routine_models.dart';
import 'package:gym_tracker/features/routines/providers/routine_providers.dart';
import 'package:gym_tracker/features/workout/providers/workout_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_env.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late String bench;
  late String squat;

  setUp(() async {
    db = newTestDatabase();
    SharedPreferences.setMockInitialValues({});
    final ids = SequentialIds();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider
            .overrideWithValue(await SharedPreferences.getInstance()),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 10, 18)),
        idGeneratorProvider.overrideWithValue(ids.call),
      ],
    );
    final fx = Fixtures(db, ids);
    bench = await fx.exercise('Press de banca');
    squat = await fx.exercise('Sentadilla');
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('la nota de la rutina llega a la sesión que sale de ella', () async {
    final routineId =
        await container.read(routineRepositoryProvider).createRoutine(
      name: 'Pierna y empuje',
      exercises: [
        RoutineExerciseDraft(
          exerciseId: bench,
          exerciseName: 'Press de banca',
          targetSets: 3,
          targetRepsMin: 8,
          targetRepsMax: 12,
          notes: '  3 s bajando ',
        ),
        RoutineExerciseDraft(
          exerciseId: squat,
          exerciseName: 'Sentadilla',
          targetSets: 3,
          targetRepsMin: 5,
          targetRepsMax: 5,
        ),
      ],
    );
    final workout = container.read(workoutRepositoryProvider);
    final session = await workout.startSessionFromRoutine(routineId);

    // autoDispose: se mantiene vivo mientras se espera.
    Future<String?> note(String sessionId, String exerciseId) async {
      final provider =
          routineNoteProvider((sessionId: sessionId, exerciseId: exerciseId));
      final sub = container.listen(provider, (_, _) {});
      try {
        return await container.read(provider.future);
      } finally {
        sub.close();
      }
    }

    expect(await note(session.id, bench), '3 s bajando');
    expect(await note(session.id, squat), isNull);

    // Un entreno libre no tiene notas de rutina.
    await workout.endSession(session.id);
    final free = await workout.startSession();
    await workout.addLoggedExercise(sessionId: free.id, exerciseId: bench);
    expect(await note(free.id, bench), isNull);
  });
}
