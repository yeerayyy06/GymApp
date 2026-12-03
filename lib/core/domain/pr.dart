import '../utils/one_rep_max.dart';

/// Tipo de récord personal que bate una serie.
enum PrKind {
  /// Más peso que cualquier serie de trabajo anterior del ejercicio.
  weight,

  /// Más 1RM estimado (Epley) que cualquier serie anterior del ejercicio.
  oneRm,
}

/// Margen para comparar pesos/1RM en coma flotante: hay que superar el
/// mejor registro anterior en más de esto para que cuente como récord.
const double prEpsilon = 0.001;

/// Lo mínimo de una serie registrada para calcular récords.
class PrSetRecord {
  const PrSetRecord({
    required this.setId,
    required this.exerciseId,
    required this.sessionId,
    required this.sessionStartedAt,
    required this.orderInSession,
    required this.setNumber,
    required this.weightKg,
    required this.reps,
    this.isWarmup = false,
    this.isCompleted = true,
    this.isDeleted = false,
  });

  final String setId;
  final String exerciseId;
  final String sessionId;
  final DateTime sessionStartedAt;

  /// Posición del ejercicio dentro de la sesión (`LoggedExercises.orderInSession`).
  final int orderInSession;
  final int setNumber;
  final double weightKg;
  final int reps;
  final bool isWarmup;
  final bool isCompleted;

  /// true si la serie, su ejercicio registrado o su sesión están borrados.
  final bool isDeleted;

  /// Solo cuentan las series de trabajo completadas y vivas.
  bool get countsForPr => !isWarmup && isCompleted && !isDeleted;
}

/// Orden cronológico de las series: `startedAt` de la sesión, luego
/// `orderInSession`, luego `setNumber`. El id de sesión (tras la fecha) y el
/// de serie (al final) solo desempatan para que el resultado sea
/// determinista y las series de una sesión queden contiguas.
int compareSetRecordsChronologically(PrSetRecord a, PrSetRecord b) {
  var c = a.sessionStartedAt.compareTo(b.sessionStartedAt);
  if (c != 0) return c;
  c = a.sessionId.compareTo(b.sessionId);
  if (c != 0) return c;
  c = a.orderInSession.compareTo(b.orderInSession);
  if (c != 0) return c;
  c = a.setNumber.compareTo(b.setNumber);
  if (c != 0) return c;
  return a.setId.compareTo(b.setId);
}

/// Calcula qué series batieron un récord EN SU MOMENTO.
///
/// Reglas:
/// - Las series se recorren en orden cronológico
///   ([compareSetRecordsChronologically]).
/// - Se ignoran las de calentamiento, las no completadas y las borradas.
/// - Una serie es récord de peso si su `weightKg` supera (en más de
///   [prEpsilon]) el mejor peso de TODAS las series anteriores de ese
///   ejercicio; el récord de 1RM funciona igual con Epley
///   ([estimatedOneRepMax]).
/// - La primera sesión de cada ejercicio no tiene récords: fija la base.
/// - Dentro de una sesión, cada serie se compara también con las anteriores
///   de esa misma sesión (repetir el peso récord no vuelve a ser récord).
///
/// Devuelve `setId → tipos de récord`; las series sin récord no aparecen.
Map<String, Set<PrKind>> computePrEvents(Iterable<PrSetRecord> records) {
  final sorted = records.where((r) => r.countsForPr).toList()
    ..sort(compareSetRecordsChronologically);

  final result = <String, Set<PrKind>>{};
  final baselineSession = <String, String>{}; // exerciseId → 1ª sesión
  final bestWeight = <String, double>{};
  final bestOneRm = <String, double>{};

  for (final r in sorted) {
    final est = estimatedOneRepMax(weightKg: r.weightKg, reps: r.reps);
    final firstSession =
        baselineSession.putIfAbsent(r.exerciseId, () => r.sessionId);
    // En la primera sesión todavía no hay "anteriores" con los que competir.
    final prevWeight = bestWeight[r.exerciseId] ?? double.negativeInfinity;
    final prevOneRm = bestOneRm[r.exerciseId] ?? double.negativeInfinity;

    if (firstSession != r.sessionId) {
      final kinds = <PrKind>{
        if (r.weightKg > prevWeight + prEpsilon) PrKind.weight,
        if (est > prevOneRm + prEpsilon) PrKind.oneRm,
      };
      if (kinds.isNotEmpty) result[r.setId] = kinds;
    }

    if (r.weightKg > prevWeight) bestWeight[r.exerciseId] = r.weightKg;
    if (est > prevOneRm) bestOneRm[r.exerciseId] = est;
  }
  return result;
}
