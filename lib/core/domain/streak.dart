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

// ─── Racha semanal con recuperación y semanas de descanso ─────────────────
//
// Basado en Silverman y Barasch (JCR 2023): ver una racha "rota" reduce la
// constancia aunque el comportamiento sea el mismo, y poder repararla
// (volviendo a hacer la conducta) atenúa ese efecto. Por eso la app nunca
// muestra una racha rota y permite recuperar una semana fallada.

/// Estado de una semana (lunes–domingo) para la racha.
enum WeekStatus {
  /// Al menos una sesión.
  trained,

  /// Sin sesiones, pero recuperada con [sessionsToRepairWeek] sesiones la
  /// semana siguiente.
  repaired,

  /// Declarada de descanso (descarga, viaje, enfermedad): no rompe la
  /// racha ni suma.
  rest,

  /// La semana pasada sin sesiones: aún se puede recuperar esta semana.
  recoverable,

  /// Sin sesiones y ya no se puede recuperar.
  missed,

  /// La semana en curso, todavía sin sesiones.
  inProgress,
}

/// Sesiones necesarias la semana siguiente para recuperar una semana
/// fallada: la de esa semana más una extra.
const int sessionsToRepairWeek = 2;

class WeekRecord {
  const WeekRecord({
    required this.weekStart,
    required this.sessions,
    required this.status,
  });

  final DateTime weekStart;
  final int sessions;
  final WeekStatus status;
}

class StreakSummary {
  const StreakSummary({
    required this.current,
    required this.best,
    required this.activeWeeksLast12,
    required this.thisWeekCounts,
    required this.sessionsToRecover,
    required this.weeks,
  });

  /// Semanas seguidas (entrenadas o recuperadas). Las de descanso y la
  /// semana pasada aún recuperable no la rompen ni suman.
  final int current;

  /// Mejor racha histórica con las mismas reglas.
  final int best;

  /// Semanas entrenadas o recuperadas entre las 12 últimas (con la actual).
  final int activeWeeksLast12;

  /// La semana en curso ya cuenta (tiene alguna sesión o es de descanso).
  final bool thisWeekCounts;

  /// Sesiones que faltan esta semana para recuperar la pasada (0 = nada
  /// que recuperar).
  final int sessionsToRecover;

  /// Las 12 últimas semanas, de la más reciente a la más antigua.
  final List<WeekRecord> weeks;

  bool get hasHistory => best > 0 || weeks.any((w) => w.sessions > 0);
}

/// Cuenta para la racha: semana entrenada o recuperada.
bool isActiveWeek(WeekStatus s) =>
    s == WeekStatus.trained || s == WeekStatus.repaired;

/// No suma, pero tampoco corta la racha (descanso, recuperable, en curso).
bool keepsStreak(WeekStatus s) =>
    s == WeekStatus.rest ||
    s == WeekStatus.recoverable ||
    s == WeekStatus.inProgress;

/// Sesiones por semana y estado de cada semana según las reglas de la racha.
class _WeekCalendar {
  _WeekCalendar(
    Iterable<DateTime> sessionStarts,
    DateTime now,
    Set<DateTime> restWeeks,
  )   : current = startOfWeek(now),
        rest = {for (final r in restWeeks) startOfWeek(r)} {
    for (final s in sessionStarts) {
      final w = startOfWeek(s);
      counts[w] = (counts[w] ?? 0) + 1;
    }
  }

  final counts = <DateTime, int>{};
  final Set<DateTime> rest;
  final DateTime current;

  int sessionsIn(DateTime w) => counts[w] ?? 0;

  WeekStatus statusOf(DateTime w) {
    if (sessionsIn(w) > 0) return WeekStatus.trained;
    if (rest.contains(w)) return WeekStatus.rest;
    if (w == current) return WeekStatus.inProgress;
    final next = addDays(w, 7);
    if (sessionsIn(next) >= sessionsToRepairWeek) return WeekStatus.repaired;
    if (next == current) return WeekStatus.recoverable;
    return WeekStatus.missed;
  }

  WeekRecord record(DateTime w) =>
      WeekRecord(weekStart: w, sessions: sessionsIn(w), status: statusOf(w));
}

/// Estado de cada semana (lunes) desde la que contiene [from] hasta la que
/// contiene [to], en orden, con las reglas de la racha.
List<WeekRecord> weekRecords(
  Iterable<DateTime> sessionStarts,
  DateTime now, {
  required DateTime from,
  required DateTime to,
  Set<DateTime> restWeeks = const {},
}) {
  final cal = _WeekCalendar(sessionStarts, now, restWeeks);
  final last = startOfWeek(to);
  return [
    for (var w = startOfWeek(from); !w.isAfter(last); w = addDays(w, 7))
      cal.record(w),
  ];
}

/// Racha más larga en [weeks] (en orden cronológico), con las reglas de la
/// racha.
int longestRun(Iterable<WeekRecord> weeks) {
  var best = 0;
  var run = 0;
  for (final w in weeks) {
    if (isActiveWeek(w.status)) {
      run++;
      if (run > best) best = run;
    } else if (!keepsStreak(w.status)) {
      run = 0;
    }
  }
  return best;
}

StreakSummary computeStreakSummary(
  Iterable<DateTime> sessionStarts,
  DateTime now, {
  Set<DateTime> restWeeks = const {},
}) {
  final cal = _WeekCalendar(sessionStarts, now, restWeeks);
  final counts = cal.counts;
  final rest = cal.rest;
  final current = cal.current;
  int sessionsIn(DateTime w) => cal.sessionsIn(w);
  WeekStatus statusOf(DateTime w) => cal.statusOf(w);

  // Racha actual: hacia atrás desde la semana en curso.
  var streak = 0;
  var cursor = current;
  while (true) {
    final st = statusOf(cursor);
    if (isActiveWeek(st)) {
      streak++;
    } else if (!keepsStreak(st)) {
      break;
    }
    cursor = addDays(cursor, -7);
  }

  // Mejor racha: hacia delante desde la primera semana con datos.
  var best = streak;
  final starts = [...counts.keys, ...rest];
  if (starts.isNotEmpty) {
    final first = starts.reduce((a, b) => a.isBefore(b) ? a : b);
    final run = longestRun([
      for (var w = first; !w.isAfter(current); w = addDays(w, 7)) cal.record(w),
    ]);
    if (run > best) best = run;
  }

  final weeks = [
    for (var i = 0; i < 12; i++)
      () {
        final w = addDays(current, -7 * i);
        return WeekRecord(
          weekStart: w,
          sessions: sessionsIn(w),
          status: statusOf(w),
        );
      }(),
  ];
  final previous = addDays(current, -7);
  final recoverable = statusOf(previous) == WeekStatus.recoverable;

  return StreakSummary(
    current: streak,
    best: best,
    activeWeeksLast12: weeks.where((w) => isActiveWeek(w.status)).length,
    thisWeekCounts: sessionsIn(current) > 0 || rest.contains(current),
    // Solo tiene sentido recuperar si queda una racha que salvar.
    sessionsToRecover: recoverable && streak > 0
        ? sessionsToRepairWeek - sessionsIn(current)
        : 0,
    weeks: weeks,
  );
}
