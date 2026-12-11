import '../utils/one_rep_max.dart';
import 'year_review.dart' show ReviewSet;

/// Lo que más ha subido últimamente: el ejercicio con mayor ganancia de
/// 1RM estimado entre su primera sesión de la ventana y lo mejor de sus
/// dos últimas. Es el titular de Progreso ("+9 kg en press de banca").
class ProgressFinding {
  const ProgressFinding({
    required this.exerciseId,
    required this.exerciseName,
    required this.fromKg,
    required this.toKg,
    required this.first,
    required this.last,
    required this.points,
  });

  final String exerciseId;
  final String exerciseName;

  /// Mejor 1RM estimado de la primera sesión de la ventana.
  final double fromKg;

  /// Mejor 1RM estimado de las dos últimas sesiones.
  final double toKg;

  final DateTime first;
  final DateTime last;

  /// Mejor 1RM estimado de cada sesión, en orden.
  final List<(DateTime, double)> points;

  double get gainKg => toKg - fromKg;

  /// Semanas entre la primera y la última sesión (al menos 1).
  int get weeks {
    final days = DateTime.utc(last.year, last.month, last.day)
        .difference(DateTime.utc(first.year, first.month, first.day))
        .inDays;
    return days < 7 ? 1 : (days / 7).round();
  }
}

/// Busca el ejercicio que más ha progresado en las últimas [weeks]
/// semanas. Solo cuenta series con carga de 1 a 12 repeticiones (fuera de
/// ese rango la estimación del 1RM no es fiable), exige al menos tres
/// sesiones del ejercicio y una ganancia de 1 kg o más. null si nada
/// cumple.
ProgressFinding? bestProgress(
  Iterable<ReviewSet> sets,
  DateTime now, {
  int weeks = 12,
}) {
  final start = DateTime(now.year, now.month, now.day - weeks * 7);
  final bySession = <String, Map<DateTime, double>>{};
  final names = <String, String>{};
  for (final s in sets) {
    if (s.sessionStart.isBefore(start) || s.sessionStart.isAfter(now)) {
      continue;
    }
    if (s.weightKg <= 0 || s.reps < 1 || s.reps > 12) continue;
    final e1rm = estimatedOneRepMax(weightKg: s.weightKg, reps: s.reps);
    final sessions = bySession.putIfAbsent(s.exerciseId, () => {});
    final prev = sessions[s.sessionStart];
    if (prev == null || e1rm > prev) sessions[s.sessionStart] = e1rm;
    names[s.exerciseId] = s.exerciseName;
  }

  ProgressFinding? best;
  bySession.forEach((id, sessions) {
    if (sessions.length < 3) return;
    final ordered = sessions.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final from = ordered.first.value;
    final tail = ordered.sublist(ordered.length - 2);
    final to = tail.map((e) => e.value).reduce((a, b) => a > b ? a : b);
    if (to - from < 1) return;
    final candidate = ProgressFinding(
      exerciseId: id,
      exerciseName: names[id]!,
      fromKg: from,
      toKg: to,
      first: ordered.first.key,
      last: ordered.last.key,
      points: [for (final e in ordered) (e.key, e.value)],
    );
    if (best == null ||
        candidate.gainKg > best!.gainKg ||
        (candidate.gainKg == best!.gainKg &&
            candidate.gainKg / candidate.fromKg >
                best!.gainKg / best!.fromKg)) {
      best = candidate;
    }
  });
  return best;
}
