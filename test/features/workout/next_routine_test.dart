import 'package:flutter_test/flutter_test.dart';

import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/features/routines/data/routine_models.dart';
import 'package:gym_tracker/features/workout/providers/today_providers.dart';

void main() {
  final t0 = DateTime(2026, 12, 1);

  RoutineWithExercises routine(String name, String? dayId) =>
      RoutineWithExercises(
        routine: RoutineRow(
          id: name,
          name: name,
          isArchived: false,
          createdAt: t0,
          updatedAt: t0,
        ),
        dayId: dayId,
        exercises: const [],
      );

  final push = routine('Push', 'd-push');
  final pull = routine('Pull', 'd-pull');
  final legs = routine('Legs', 'd-legs');

  test('sin rutinas no hay nada que sugerir', () {
    expect(pickNextRoutine(const [], const {}), isNull);
  });

  test('la primera que nunca se ha hecho, en el orden de la lista', () {
    final next = pickNextRoutine(
      [push, pull, legs],
      {'d-push': DateTime(2026, 12, 7)},
    );
    expect(next, same(pull));
  });

  test('si todas se han hecho, la que lleva más tiempo sin hacerse', () {
    final next = pickNextRoutine([push, pull, legs], {
      'd-push': DateTime(2026, 12, 7),
      'd-pull': DateTime(2026, 12, 8),
      'd-legs': DateTime(2026, 12, 10),
    });
    expect(next, same(push));
  });

  test('una rutina sin día cuenta como no hecha', () {
    final loose = routine('Suelta', null);
    final next = pickNextRoutine([push, loose], {
      'd-push': DateTime(2026, 12, 7),
    });
    expect(next, same(loose));
  });
}
