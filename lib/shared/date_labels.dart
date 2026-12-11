/// Etiquetas de fecha para la interfaz (en español).
library;

const _weekdays = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

const _monthsShort = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sept',
  'oct',
  'nov',
  'dic',
];

const weekdayInitials = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

String capitalize(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// "Press de banca" → "press de banca", para meter un nombre en una
/// frase. Respeta las siglas ("RDL rumano" se queda igual).
String decapitalize(String s) {
  if (s.length < 2) return s.toLowerCase();
  final second = s[1];
  if (second.toUpperCase() == second && second.toLowerCase() != second) {
    return s;
  }
  return '${s[0].toLowerCase()}${s.substring(1)}';
}

String weekdayName(DateTime d) => _weekdays[d.weekday - 1];

String monthName(int month) => _months[month - 1];

/// "jueves, 3 de diciembre"
String longDate(DateTime d) =>
    '${weekdayName(d)}, ${d.day} de ${_months[d.month - 1]}';

/// "3 dic" (o "3 dic 2025" si no es del año en curso)
String shortDate(DateTime d, {DateTime? now}) {
  final base = '${d.day} ${_monthsShort[d.month - 1]}';
  final ref = now ?? DateTime.now();
  return d.year == ref.year ? base : '$base ${d.year}';
}

/// "Diciembre 2026"
String monthYear(DateTime d) => '${capitalize(_months[d.month - 1])} ${d.year}';

/// "19:22"
String clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Lunes de la semana de [d] (aritmética de calendario, segura con
/// los cambios de hora).
DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// "1 h 08 min", "42 min", "35 s"
String durationLabel(Duration d) {
  if (d.inHours > 0) {
    final m = d.inMinutes.remainder(60);
    return m == 0 ? '${d.inHours} h' : '${d.inHours} h $m min';
  }
  if (d.inMinutes > 0) return '${d.inMinutes} min';
  return '${d.inSeconds} s';
}

/// Número con separador decimal español ("72,5").
String decimal(double v, {int digits = 1}) {
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(digits);
  return s.replaceAll('.', ',');
}

/// Días de calendario entre [from] y [to] (ignora horas y cambios de
/// hora: compara fechas en UTC).
int daysBetween(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day))
    .inDays;

/// Etiqueta de lista: "Hoy", "Ayer", "Martes" (esta semana) o "12 nov".
String relativeDay(DateTime d, DateTime now) {
  final diff = daysBetween(d, now);
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Ayer';
  if (diff > 1 && diff < 7) return capitalize(weekdayName(d));
  return shortDate(d, now: now);
}
