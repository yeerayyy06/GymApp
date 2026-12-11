import 'dart:math' as math;

import '../utils/formatters.dart';
import '../utils/one_rep_max.dart';
import 'muscle_group.dart';
import 'streak.dart';

/// Serie de trabajo completada de una sesión terminada: lo que necesita el
/// resumen del año.
class ReviewSet {
  const ReviewSet({
    required this.sessionId,
    required this.sessionStart,
    required this.sessionEnd,
    required this.exerciseId,
    required this.exerciseName,
    required this.weightKg,
    required this.reps,
    this.primaryMuscles = const [],
    this.isPr = false,
  });

  final String sessionId;
  final DateTime sessionStart;
  final DateTime sessionEnd;
  final String exerciseId;
  final String exerciseName;
  final double weightKg;
  final int reps;
  final List<MuscleGroup> primaryMuscles;

  /// Batió un récord en su momento (peso o 1RM estimado).
  final bool isPr;
}

/// Franja del día en la que empieza una sesión.
enum DayPart { morning, afternoon, evening }

DayPart dayPartOf(DateTime t) {
  if (t.hour >= 5 && t.hour < 14) return DayPart.morning;
  if (t.hour >= 14 && t.hour < 21) return DayPart.afternoon;
  return DayPart.evening;
}

/// Un ejercicio a lo largo del año.
class ExerciseYear {
  const ExerciseYear({
    required this.exerciseId,
    required this.name,
    required this.sessions,
    required this.sets,
    required this.bestWeightKg,
    required this.bestWeightReps,
    required this.firstE1rmKg,
    required this.bestE1rmKg,
  });

  final String exerciseId;
  final String name;
  final int sessions;
  final int sets;

  /// Serie más pesada del año (y sus repeticiones).
  final double bestWeightKg;
  final int bestWeightReps;

  /// Mejor 1RM estimado de la primera sesión del año y de todo el año.
  final double firstE1rmKg;
  final double bestE1rmKg;

  double get gainKg => bestE1rmKg - firstE1rmKg;

  double get gainRatio => firstE1rmKg <= 0 ? 0 : gainKg / firstE1rmKg;
}

class YearReview {
  const YearReview({
    required this.year,
    required this.isComplete,
    required this.workouts,
    required this.timeTrained,
    required this.volumeKg,
    required this.sets,
    required this.reps,
    required this.prs,
    required this.workoutsByMonth,
    required this.weeks,
    required this.activeWeeks,
    required this.elapsedWeeks,
    required this.bestStreak,
    required this.favoriteWeekday,
    required this.favoriteDayPart,
    required this.exercises,
    required this.gains,
    required this.muscleSets,
    required this.bodyweight,
  });

  final int year;

  /// El año ya terminó (si no, el resumen va del 1 de enero a hoy).
  final bool isComplete;

  final int workouts;
  final Duration timeTrained;

  /// Peso × repeticiones de las series de trabajo, como en el historial.
  final double volumeKg;
  final int sets;
  final int reps;

  /// Series que batieron un récord.
  final int prs;

  /// Entrenamientos por mes, de enero (índice 0) a diciembre.
  final List<int> workoutsByMonth;

  /// Todas las semanas del año (lunes), con su estado de racha; las que aún
  /// no han llegado también están (ver [isFutureWeek]).
  final List<WeekRecord> weeks;

  /// Semanas entrenadas o recuperadas.
  final int activeWeeks;

  /// Semanas del año transcurridas (con la actual).
  final int elapsedWeeks;

  /// Racha semanal más larga dentro del año.
  final int bestStreak;

  /// 1 = lunes … 7 = domingo; null sin entrenamientos.
  final int? favoriteWeekday;
  final DayPart? favoriteDayPart;

  /// Ejercicios por series de trabajo, de más a menos.
  final List<ExerciseYear> exercises;

  /// Donde más subió el 1RM estimado (al menos 3 sesiones), de más a menos.
  final List<ExerciseYear> gains;

  /// Series de trabajo por músculo principal, de más a menos.
  final List<MapEntry<MuscleGroup, int>> muscleSets;

  /// Primer y último registro de peso corporal del año (si hay dos o más).
  final ({double firstKg, double lastKg})? bodyweight;

  bool get isEmpty => workouts == 0;

  Duration get averageSession =>
      workouts == 0 ? Duration.zero : timeTrained ~/ workouts;

  /// Mes con más entrenamientos (1–12), el primero si hay empate.
  int? get bestMonth {
    var best = 0;
    for (var m = 1; m < 12; m++) {
      if (workoutsByMonth[m] > workoutsByMonth[best]) best = m;
    }
    return workoutsByMonth[best] == 0 ? null : best + 1;
  }

  bool isFutureWeek(WeekRecord w, DateTime now) =>
      w.weekStart.isAfter(startOfWeek(now));
}

/// Años con algún entrenamiento, del más reciente al más antiguo.
List<int> reviewYears(Iterable<ReviewSet> sets) =>
    {for (final s in sets) s.sessionStart.year}.toList()
      ..sort((a, b) => b.compareTo(a));

/// Una sesión olvidada abierta no debe inflar el tiempo entrenado.
const Duration maxCountedSession = Duration(hours: 4);

YearReview computeYearReview({
  required int year,
  required DateTime now,
  required Iterable<ReviewSet> sets,
  Iterable<({DateTime at, double kg})> bodyweight = const [],
  Set<DateTime> restWeeks = const {},
}) {
  final start = DateTime(year);
  final end = DateTime(year + 1);
  bool inYear(DateTime t) => !t.isBefore(start) && t.isBefore(end);
  final yearSets = [for (final s in sets) if (inYear(s.sessionStart)) s];

  // Sesiones.
  final sessions = <String, ReviewSet>{};
  for (final s in yearSets) {
    sessions.putIfAbsent(s.sessionId, () => s);
  }
  var time = Duration.zero;
  final byMonth = List<int>.filled(12, 0);
  final byWeekday = List<int>.filled(7, 0);
  final byPart = {for (final p in DayPart.values) p: 0};
  for (final s in sessions.values) {
    final d = s.sessionEnd.difference(s.sessionStart);
    if (!d.isNegative) time += d > maxCountedSession ? maxCountedSession : d;
    byMonth[s.sessionStart.month - 1]++;
    byWeekday[s.sessionStart.weekday - 1]++;
    byPart[dayPartOf(s.sessionStart)] = byPart[dayPartOf(s.sessionStart)]! + 1;
  }
  int? favoriteWeekday;
  if (sessions.isNotEmpty) {
    var best = 0;
    for (var i = 1; i < 7; i++) {
      if (byWeekday[i] > byWeekday[best]) best = i;
    }
    favoriteWeekday = best + 1;
  }
  DayPart? favoritePart;
  if (sessions.isNotEmpty) {
    favoritePart = DayPart.values.reduce((a, b) => byPart[b]! > byPart[a]! ? b : a);
  }

  // Series, ejercicios y músculos.
  var volume = 0.0;
  var reps = 0;
  var prs = 0;
  final muscles = <MuscleGroup, int>{};
  final perExercise = <String, List<ReviewSet>>{};
  for (final s in yearSets) {
    volume += s.weightKg * s.reps;
    reps += s.reps;
    if (s.isPr) prs++;
    for (final m in s.primaryMuscles) {
      muscles[m] = (muscles[m] ?? 0) + 1;
    }
    perExercise.putIfAbsent(s.exerciseId, () => []).add(s);
  }
  final exercises = <ExerciseYear>[];
  for (final list in perExercise.values) {
    list.sort((a, b) => a.sessionStart.compareTo(b.sessionStart));
    final firstSession = list.first.sessionId;
    var heaviest = list.first;
    var firstE1rm = 0.0;
    var bestE1rm = 0.0;
    for (final s in list) {
      if (s.weightKg > heaviest.weightKg ||
          (s.weightKg == heaviest.weightKg && s.reps > heaviest.reps)) {
        heaviest = s;
      }
      final e1rm = estimatedOneRepMax(weightKg: s.weightKg, reps: s.reps);
      bestE1rm = math.max(bestE1rm, e1rm);
      if (s.sessionId == firstSession) firstE1rm = math.max(firstE1rm, e1rm);
    }
    exercises.add(ExerciseYear(
      exerciseId: list.first.exerciseId,
      name: list.first.exerciseName,
      sessions: {for (final s in list) s.sessionId}.length,
      sets: list.length,
      bestWeightKg: heaviest.weightKg,
      bestWeightReps: heaviest.reps,
      firstE1rmKg: firstE1rm,
      bestE1rmKg: bestE1rm,
    ));
  }
  exercises.sort((a, b) {
    final bySets = b.sets.compareTo(a.sets);
    return bySets != 0 ? bySets : a.name.compareTo(b.name);
  });
  final gains = [
    for (final e in exercises)
      if (e.sessions >= 3 && e.firstE1rmKg > 0 && e.gainKg >= 0.5) e,
  ]..sort((a, b) => b.gainRatio.compareTo(a.gainRatio));

  // Semanas: las del año entero, con las reglas de la racha.
  final weeks = weekRecords(
    sessions.values.map((s) => s.sessionStart),
    now,
    from: start,
    to: DateTime(year, 12, 31),
    restWeeks: restWeeks,
  );
  final current = startOfWeek(now);
  final elapsed = [for (final w in weeks) if (!w.weekStart.isAfter(current)) w];

  // Peso corporal.
  final weights = [for (final b in bodyweight) if (inYear(b.at)) b]
    ..sort((a, b) => a.at.compareTo(b.at));

  return YearReview(
    year: year,
    isComplete: !now.isBefore(end),
    workouts: sessions.length,
    timeTrained: time,
    volumeKg: volume,
    sets: yearSets.length,
    reps: reps,
    prs: prs,
    workoutsByMonth: byMonth,
    weeks: weeks,
    activeWeeks: elapsed.where((w) => isActiveWeek(w.status)).length,
    elapsedWeeks: elapsed.length,
    bestStreak: longestRun(elapsed),
    favoriteWeekday: favoriteWeekday,
    favoriteDayPart: favoritePart,
    exercises: exercises,
    gains: gains,
    muscleSets: muscles.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value)),
    bodyweight: weights.length < 2
        ? null
        : (firstKg: weights.first.kg, lastKg: weights.last.kg),
  );
}
