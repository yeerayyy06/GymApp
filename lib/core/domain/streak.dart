import '../utils/formatters.dart';

/// Rachas de entrenamiento calculadas sobre fechas de calendario locales
/// (vía [startOfDay], [startOfWeek] y [addDays]), así que los cambios de
/// hora no cortan ni alargan una racha.

/// Semanas consecutivas (lunes–domingo) con al menos una sesión.
///
/// Cuenta desde la semana actual si ya tiene alguna sesión; si no, desde la
/// semana pasada (la semana en curso todavía "no ha fallado").
/// [sessionStarts] son los `startedAt` de las sesiones terminadas.
int weekStreak(Iterable<DateTime> sessionStarts, DateTime now) {
  final weeks = {for (final s in sessionStarts) startOfWeek(s)};
  var cursor = startOfWeek(now);
  if (!weeks.contains(cursor)) cursor = addDays(cursor, -7);
  var streak = 0;
  while (weeks.contains(cursor)) {
    streak++;
    cursor = addDays(cursor, -7);
  }
  return streak;
}

/// Días consecutivos con al menos una sesión, desde hoy hacia atrás (si hoy
/// todavía no hay sesión, desde ayer para no romper la racha por la mañana).
int dayStreak(Iterable<DateTime> sessionStarts, DateTime now) {
  final days = {for (final s in sessionStarts) startOfDay(s)};
  var cursor = startOfDay(now);
  if (!days.contains(cursor)) cursor = addDays(cursor, -1);
  var streak = 0;
  while (days.contains(cursor)) {
    streak++;
    cursor = addDays(cursor, -1);
  }
  return streak;
}

/// Días de la semana (1 = lunes … 7 = domingo, como [DateTime.weekday]) con
/// alguna sesión en la semana lunes–domingo que contiene [now].
Set<int> trainedWeekdaysInWeek(Iterable<DateTime> sessionStarts, DateTime now) {
  final weekStart = startOfWeek(now);
  final nextWeekStart = addDays(weekStart, 7);
  return {
    for (final s in sessionStarts)
      if (!s.isBefore(weekStart) && s.isBefore(nextWeekStart)) s.weekday,
  };
}
