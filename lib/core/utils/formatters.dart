const List<String> _monthsAbbrEs = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

const List<String> _weekdaysEs = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

String formatDuration(Duration d) {
  if (d.inHours > 0) {
    final mins = d.inMinutes.remainder(60);
    return '${d.inHours}h ${mins}min';
  }
  if (d.inMinutes > 0) return '${d.inMinutes}min';
  return '${d.inSeconds}s';
}

String formatWeightKg(double kg) {
  if (kg == kg.roundToDouble()) return '${kg.toStringAsFixed(0)} kg';
  return '${kg.toStringAsFixed(1)} kg';
}

String formatVolume(double kg) {
  if (kg >= 1000) return '${(kg / 1000).toStringAsFixed(1)} t';
  return '${kg.toStringAsFixed(0)} kg';
}

String formatNumber(num value) => value.toStringAsFixed(0);

String formatDate(DateTime dt) {
  return '${dt.day.toString().padLeft(2, '0')} '
      '${_monthsAbbrEs[dt.month - 1]} '
      '${dt.year}';
}

String formatTime(DateTime dt) {
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// 'Hoy', 'Ayer', el día de la semana (2–6 días) o la fecha completa.
///
/// Cuenta días de CALENDARIO ([calendarDaysBetween]), no bloques de 24 h,
/// así que un cambio de hora (DST) no la descuadra.
String formatRelativeDate(DateTime dt, DateTime now) {
  final diffDays = calendarDaysBetween(dt, now);
  if (diffDays == 0) return 'Hoy';
  if (diffDays == 1) return 'Ayer';
  if (diffDays > 1 && diffDays < 7) {
    return _weekdaysEs[dt.weekday - 1];
  }
  return formatDate(dt);
}

// ─── Calendario (seguro frente a cambios de hora) ───────────────────────
//
// `DateTime.difference(...).inDays` y `add/subtract(Duration(days: n))`
// trabajan con bloques de 24 h. Con horario de verano (Europe/Madrid) un
// "día" puede durar 23 o 25 h, y además `inDays` trunca: el martes a las
// 19:22 y el jueves a las 18:00 están a 1 día y 22 h, que `inDays` convierte
// en "1 día" (→ "Ayer"). Estas funciones operan sobre fechas de calendario.

/// Número de días de calendario desde la fecha de [from] hasta la de [to]
/// (positivo si [to] es posterior). Ignora la hora del día: martes 23:59 →
/// miércoles 00:01 es 1 día; martes 00:01 → martes 23:59 es 0.
///
/// Ambos valores se interpretan en hora local (si llega un `DateTime` UTC se
/// convierte con `toLocal()`). El cálculo se hace sobre medianoches UTC,
/// que siempre distan múltiplos exactos de 24 h, así que el cambio de hora
/// no afecta.
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = from.toLocal();
  final b = to.toLocal();
  final utcA = DateTime.utc(a.year, a.month, a.day);
  final utcB = DateTime.utc(b.year, b.month, b.day);
  return utcB.difference(utcA).inDays;
}

/// [d] desplazado [n] días de calendario (n puede ser negativo), conservando
/// la hora "de reloj". Se construye con `DateTime(y, m, d + n, ...)`, que
/// normaliza fin de mes/año y respeta el cambio de hora: medianoche + 1 día
/// es siempre la medianoche siguiente (cosa que `add(Duration(days: 1))` no
/// garantiza). Si [d] es UTC el resultado también lo es.
DateTime addDays(DateTime d, int n) {
  if (d.isUtc) {
    return DateTime.utc(d.year, d.month, d.day + n, d.hour, d.minute,
        d.second, d.millisecond, d.microsecond);
  }
  return DateTime(d.year, d.month, d.day + n, d.hour, d.minute, d.second,
      d.millisecond, d.microsecond);
}

/// Etiqueta relativa en días de calendario para mostrar "cuándo fue":
/// - 0 → 'Hoy', 1 → 'Ayer', 2–6 → 'Hace N días'
/// - 7–29 → 'Hace 1 semana' / 'Hace N semanas' (semanas completas)
/// - 30–364 → 'Hace 1 mes' / 'Hace N meses' (bloques de 30 días)
/// - ≥ 365 → 'Hace 1 año' / 'Hace N años'
/// - Fechas futuras (p. ej. un peso con fecha de mañana): 'Mañana' /
///   'En N días'.
///
/// Ejemplo: martes 19:22 visto el jueves 18:00 → 'Hace 2 días' (no 'Ayer').
String relativeDayLabel(DateTime date, DateTime now) {
  final days = calendarDaysBetween(date, now);
  if (days < 0) {
    return days == -1 ? 'Mañana' : 'En ${-days} días';
  }
  if (days == 0) return 'Hoy';
  if (days == 1) return 'Ayer';
  if (days < 7) return 'Hace $days días';
  if (days < 30) {
    final weeks = days ~/ 7;
    return weeks == 1 ? 'Hace 1 semana' : 'Hace $weeks semanas';
  }
  if (days < 365) {
    final months = days ~/ 30;
    return months == 1 ? 'Hace 1 mes' : 'Hace $months meses';
  }
  final years = days ~/ 365;
  return years == 1 ? 'Hace 1 año' : 'Hace $years años';
}

/// Medianoche local del día de [dt].
DateTime startOfDay(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Lunes a medianoche (hora local) de la semana de [now] (semana lunes–
/// domingo). Construido con el constructor de calendario, así que es exacto
/// también en las semanas con cambio de hora.
DateTime startOfWeek(DateTime now) {
  return DateTime(
    now.year,
    now.month,
    now.day - (now.weekday - DateTime.monday),
  );
}

DateTime startOfMonth(DateTime now) => DateTime(now.year, now.month, 1);
