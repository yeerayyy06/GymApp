import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/domain/muscle_group.dart';
import 'package:gym_tracker/core/domain/streak.dart';
import 'package:gym_tracker/core/domain/year_review.dart';

/// Series de una sesión: `[kg, reps]`.
List<ReviewSet> session(
  String id,
  DateTime start,
  String exercise,
  List<List<num>> sets, {
  Duration length = const Duration(hours: 1),
  List<MuscleGroup> muscles = const [MuscleGroup.chest],
  Set<int> prIndexes = const {},
}) =>
    [
      for (var i = 0; i < sets.length; i++)
        ReviewSet(
          sessionId: id,
          sessionStart: start,
          sessionEnd: start.add(length),
          exerciseId: exercise,
          exerciseName: exercise,
          weightKg: sets[i][0].toDouble(),
          reps: sets[i][1].toInt(),
          primaryMuscles: muscles,
          isPr: prIndexes.contains(i),
        ),
    ];

void main() {
  final now = DateTime(2026, 12, 10, 12); // jueves

  test('año vacío', () {
    final r = computeYearReview(year: 2026, now: now, sets: const []);
    expect(r.isEmpty, isTrue);
    expect(r.bestMonth, isNull);
    expect(r.favoriteWeekday, isNull);
    expect(r.favoriteDayPart, isNull);
    expect(r.averageSession, Duration.zero);
    expect(r.isComplete, isFalse);
  });

  test('cifras del año, sin el año anterior y con tope por sesión', () {
    final sets = [
      ...session('old', DateTime(2025, 12, 30, 18), 'Banca', [
        [50, 10],
      ]),
      ...session('a', DateTime(2026, 3, 2, 18), 'Banca', [
        [60, 10],
        [60, 8],
      ], prIndexes: {0}),
      // Sesión olvidada abierta 10 h: cuenta 4.
      ...session('b', DateTime(2026, 3, 4, 19), 'Banca', [
        [62.5, 8],
      ], length: const Duration(hours: 10)),
      ...session('c', DateTime(2026, 10, 5, 9), 'Sentadilla', [
        [100, 5],
      ], muscles: const [MuscleGroup.quads, MuscleGroup.glutes]),
    ];
    final r = computeYearReview(year: 2026, now: now, sets: sets);
    expect(r.workouts, 3);
    expect(r.timeTrained, const Duration(hours: 6));
    expect(r.averageSession, const Duration(hours: 2));
    expect(r.sets, 4);
    expect(r.reps, 31);
    expect(r.volumeKg, 60 * 10 + 60 * 8 + 62.5 * 8 + 100 * 5);
    expect(r.prs, 1);
    expect(r.workoutsByMonth[2], 2);
    expect(r.workoutsByMonth[9], 1);
    expect(r.bestMonth, 3);
    expect(r.favoriteWeekday, DateTime.monday); // 2 lunes, 1 miércoles
    expect(r.favoriteDayPart, DayPart.afternoon);
    expect(r.muscleSets.first, isA<MapEntry<MuscleGroup, int>>());
    expect({for (final e in r.muscleSets) e.key: e.value}, {
      MuscleGroup.chest: 3,
      MuscleGroup.quads: 1,
      MuscleGroup.glutes: 1,
    });
    expect(reviewYears(sets), [2026, 2025]);
  });

  test('ejercicios: por series, la serie más pesada y la mejora de 1RM', () {
    final sets = [
      ...session('1', DateTime(2026, 1, 5, 18), 'Banca', [
        [60, 8],
        [60, 8],
      ]),
      ...session('2', DateTime(2026, 2, 5, 18), 'Banca', [
        [65, 8],
      ]),
      ...session('3', DateTime(2026, 3, 5, 18), 'Banca', [
        [70, 6],
        [67.5, 8],
      ]),
      ...session('2', DateTime(2026, 2, 5, 18), 'Remo', [
        [50, 10],
      ]),
      ...session('3', DateTime(2026, 3, 5, 18), 'Remo', [
        [55, 10],
      ]),
    ];
    final r = computeYearReview(year: 2026, now: now, sets: sets);
    expect(r.exercises.map((e) => (e.name, e.sets, e.sessions)),
        [('Banca', 5, 3), ('Remo', 2, 2)]);
    final bench = r.exercises.first;
    expect((bench.bestWeightKg, bench.bestWeightReps), (70.0, 6));
    expect(bench.firstE1rmKg, closeTo(60 * (1 + 8 / 30), 0.01));
    expect(bench.bestE1rmKg, closeTo(67.5 * (1 + 8 / 30), 0.01));
    expect(bench.gainRatio, closeTo(0.125, 0.001));
    // Remo solo tiene 2 sesiones: no entra en las mejoras.
    expect(r.gains.map((e) => e.name), ['Banca']);
  });

  test('semanas: recuperadas y de descanso cuentan como en la racha', () {
    final mondays = [
      DateTime(2026, 11, 2),
      DateTime(2026, 11, 9),
      // 16 nov sin sesiones, pero recuperada con 2 la semana siguiente.
      DateTime(2026, 11, 23),
      DateTime(2026, 11, 25),
      // 30 nov: semana de descanso declarada.
      DateTime(2026, 12, 7),
    ];
    final sets = [
      for (var i = 0; i < mondays.length; i++)
        ...session('s$i', mondays[i].add(const Duration(hours: 18)), 'Banca', [
          [60, 8],
        ]),
    ];
    final r = computeYearReview(
      year: 2026,
      now: now,
      sets: sets,
      restWeeks: {DateTime(2026, 12, 1)},
    );
    // Semana de 29 dic 2025 … semana de 28 dic 2026.
    expect(r.weeks.first.weekStart, DateTime(2025, 12, 29));
    expect(r.weeks.last.weekStart, DateTime(2026, 12, 28));
    expect(r.elapsedWeeks, 50);
    expect(r.activeWeeks, 5); // 4 entrenadas + 1 recuperada
    expect(r.bestStreak, 5);
    final byStart = {for (final w in r.weeks) w.weekStart: w.status};
    expect(byStart[DateTime(2026, 11, 16)], WeekStatus.repaired);
    expect(byStart[DateTime(2026, 11, 30)], WeekStatus.rest);
    expect(r.isFutureWeek(r.weeks.last, now), isTrue);
  });

  test('peso corporal: primero y último del año', () {
    final r = computeYearReview(
      year: 2026,
      now: DateTime(2027, 1, 3),
      sets: const [],
      bodyweight: [
        (at: DateTime(2026, 12, 1), kg: 71.0),
        (at: DateTime(2025, 12, 1), kg: 75.0),
        (at: DateTime(2026, 2, 1), kg: 73.5),
      ],
    );
    expect(r.bodyweight, (firstKg: 73.5, lastKg: 71.0));
    expect(r.isComplete, isTrue);
  });

  test('franja del día', () {
    expect(dayPartOf(DateTime(2026, 1, 1, 7)), DayPart.morning);
    expect(dayPartOf(DateTime(2026, 1, 1, 13, 59)), DayPart.morning);
    expect(dayPartOf(DateTime(2026, 1, 1, 14)), DayPart.afternoon);
    expect(dayPartOf(DateTime(2026, 1, 1, 21)), DayPart.evening);
    expect(dayPartOf(DateTime(2026, 1, 1, 2)), DayPart.evening);
  });
}
