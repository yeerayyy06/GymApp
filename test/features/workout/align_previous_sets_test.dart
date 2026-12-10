import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/features/workout/widgets/logged_exercise_card.dart';

LoggedSetRow row(String id, double kg, int reps, {bool warmup = false}) =>
    LoggedSetRow(
      id: id,
      loggedExerciseId: 'l',
      setNumber: 0,
      weightKg: kg,
      reps: reps,
      isWarmup: warmup,
      isCompleted: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  test('ANTERIOR empareja cada serie con la de su mismo tipo', () {
    final previous = [
      row('pw', 30, 10, warmup: true),
      row('p1', 60, 8),
      row('p2', 60, 7),
    ];
    // Hoy: sin calentamiento al principio, uno añadido al final y una
    // serie de trabajo más que la última vez.
    final today = [
      row('a', 62.5, 8),
      row('b', 62.5, 8),
      row('c', 62.5, 8),
      row('d', 40, 5, warmup: true),
    ];
    expect(alignPreviousSets(today, previous).map((s) => s?.id), [
      'p1',
      'p2',
      null,
      'pw',
    ]);
    expect(alignPreviousSets(today, const []), [null, null, null, null]);
  });
}
