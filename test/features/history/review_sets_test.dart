import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/domain/muscle_group.dart';
import 'package:gym_tracker/features/history/data/history_repository.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_env.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late HistoryRepository history;

  setUp(() {
    db = newTestDatabase();
    fx = Fixtures(db, SequentialIds());
    history = HistoryRepository(
      database: db,
      clock: () => DateTime(2026, 12, 10, 12),
    );
  });

  tearDown(() => db.close());

  test('solo series de trabajo de sesiones terminadas, con sus récords',
      () async {
    final bench = await fx.exercise('Press de banca',
        primary: const [MuscleGroup.chest, MuscleGroup.triceps]);
    // Primera sesión: nunca hay récords.
    await fx.workout(DateTime(2026, 11, 2, 18), bench, [
      [60, 8],
    ], warmups: [
      [40, 10],
    ]);
    // Segunda: más peso → récord.
    final second = await fx.workout(DateTime(2026, 11, 9, 18), bench, [
      [62.5, 8],
      [55, 8],
    ]);
    // Borrada y en curso: fuera.
    await fx.workout(DateTime(2026, 11, 16, 18), bench, [
      [200, 1],
    ], deleted: true);
    await fx.workout(DateTime(2026, 12, 10, 10), bench, [
      [70, 5],
    ], ended: false);

    final sets = await history.watchReviewSets().first;
    expect(
      sets.map((s) => (s.weightKg, s.reps, s.isPr)),
      unorderedEquals([(60.0, 8, false), (62.5, 8, true), (55.0, 8, false)]),
    );
    final pr = sets.firstWhere((s) => s.isPr);
    expect(pr.sessionId, second.session);
    expect(pr.exerciseName, 'Press de banca');
    expect(pr.primaryMuscles, [MuscleGroup.chest, MuscleGroup.triceps]);
    expect(pr.sessionEnd.difference(pr.sessionStart), const Duration(hours: 1));
  });
}
