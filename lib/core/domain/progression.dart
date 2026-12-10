/// Doble progresión con el RIR de la última serie como freno o acelerador.
///
/// Con el rango de repeticiones de la rutina (p. ej. 8–12) y las series de
/// trabajo de la última vez:
///
/// * Todas llegaron al tope del rango → sube el peso y vuelve al mínimo.
///   Si la última serie fue al fallo (RIR 0), se mantiene el peso una
///   sesión más para consolidarlo.
/// * La última serie podía haber superado el tope (reps + RIR > tope) → el
///   peso se ha quedado corto: sube ya.
/// * Si no → mismo peso y una repetición más por serie, hasta el tope.
/// * Sin carga (peso corporal) solo se suman repeticiones.
library;

import 'dart:math' as math;

/// Qué toca la próxima vez con un ejercicio.
enum ProgressionAdvice {
  /// Todas las series llegaron al tope: más peso, vuelta al mínimo.
  increaseAtTop,

  /// A la última serie le sobraban repeticiones por encima del tope.
  increaseByReserve,

  /// Llegó al tope, pero la última serie fue al fallo: repetir el peso.
  holdAfterFailure,

  /// Mismo peso, una repetición más por serie (hasta el tope).
  addReps,

  /// Sin carga: una repetición más por serie.
  addRepsBodyweight,
}

/// Serie de trabajo completada de la última sesión.
typedef ProgressionSet = ({double weightKg, int reps, double? rpe});

/// Objetivo de una serie para la próxima sesión.
typedef ProgressionTarget = ({double weightKg, int reps});

class ProgressionSuggestion {
  const ProgressionSuggestion({
    required this.advice,
    required this.targets,
    required this.repsMin,
    required this.repsMax,
    required this.incrementKg,
  });

  final ProgressionAdvice advice;

  /// Un objetivo por cada serie de la última vez, en el mismo orden.
  final List<ProgressionTarget> targets;

  /// Rango de la rutina ya normalizado (1 ≤ min ≤ max).
  final int repsMin;
  final int repsMax;

  final double incrementKg;

  bool get increasesWeight =>
      advice == ProgressionAdvice.increaseAtTop ||
      advice == ProgressionAdvice.increaseByReserve;

  /// Objetivo de la serie [index] (desde 0) de la nueva sesión. Si hoy hay
  /// más series que la última vez, se repite el último objetivo.
  ProgressionTarget targetFor(int index) =>
      targets[math.min(math.max(index, 0), targets.length - 1)];

  /// El peso objetivo si todas las series con carga comparten peso; null
  /// en pirámides o sin carga.
  double? get uniformWeightKg {
    final loaded = [
      for (final t in targets)
        if (t.weightKg > 0) (t.weightKg * 100).round(),
    ];
    if (loaded.isEmpty || loaded.toSet().length != 1) return null;
    return loaded.first / 100;
  }
}

/// RIR (repeticiones en reserva) a partir del RPE, escala de Zourdos:
/// RPE 10 = ninguna en reserva.
double rirFromRpe(double rpe) => math.max(0, 10 - rpe);

/// RPE que se guarda para un RIR elegido en la sesión.
double rpeFromRir(int rir) => (10 - rir).toDouble();

/// RIR para mostrar: "0", "2", "1,5"… y "4+" a partir de 4 (lejos del
/// fallo ya no se distingue bien).
String formatRir(double rpe) {
  final rir = (rirFromRpe(rpe) * 2).round() / 2;
  if (rir >= 4) return '4+';
  return rir == rir.roundToDouble()
      ? rir.toStringAsFixed(0)
      : rir.toStringAsFixed(1).replaceAll('.', ',');
}

/// Calcula la progresión para la próxima sesión, o null si no hay datos
/// (nunca se ha hecho el ejercicio o la rutina no tiene rango).
///
/// [previous] son las series de trabajo completadas de la última vez, en
/// orden; [incrementKg] es el salto de peso del ejercicio.
ProgressionSuggestion? suggestProgression({
  required List<ProgressionSet> previous,
  required int repsMin,
  required int repsMax,
  required double incrementKg,
}) {
  if (previous.isEmpty || math.max(repsMin, repsMax) <= 0) return null;
  final bottom = math.max(1, math.min(repsMin, repsMax));
  final top = math.max(bottom, math.max(repsMin, repsMax));

  ProgressionSuggestion build(
    ProgressionAdvice advice,
    ProgressionTarget Function(ProgressionSet s) loaded,
  ) {
    return ProgressionSuggestion(
      advice: advice,
      targets: [
        for (final s in previous)
          // Una serie sin carga solo puede progresar en repeticiones.
          s.weightKg <= 0 ? (weightKg: 0.0, reps: s.reps + 1) : loaded(s),
      ],
      repsMin: bottom,
      repsMax: top,
      incrementKg: incrementKg,
    );
  }

  if (previous.every((s) => s.weightKg <= 0)) {
    return build(
      ProgressionAdvice.addRepsBodyweight,
      (s) => (weightKg: 0.0, reps: s.reps + 1),
    );
  }

  final last = previous.last;
  final lastRir = last.rpe == null ? null : rirFromRpe(last.rpe!);
  final failed = lastRir != null && lastRir < 0.5;
  ProgressionTarget heavier(ProgressionSet s) =>
      (weightKg: s.weightKg + incrementKg, reps: bottom);

  if (previous.every((s) => s.reps >= top)) {
    if (failed) {
      return build(
        ProgressionAdvice.holdAfterFailure,
        (s) => (weightKg: s.weightKg, reps: top),
      );
    }
    return build(ProgressionAdvice.increaseAtTop, heavier);
  }
  if (!failed && lastRir != null && last.reps + lastRir > top) {
    return build(ProgressionAdvice.increaseByReserve, heavier);
  }
  return build(
    ProgressionAdvice.addReps,
    (s) => (weightKg: s.weightKg, reps: math.min(s.reps + 1, top)),
  );
}

const double _kgPerLb = 0.45359237;

/// Salto de peso por defecto según el material del ejercicio, en kg. En
/// libras ([pounds]) son saltos redondos de libras.
double defaultIncrementKg(String? equipment, {bool pounds = false}) {
  final e = (equipment ?? '').toLowerCase();
  final dumbbell = e.contains('mancuern') || e.contains('dumbbell');
  final machine =
      e.contains('máquina') || e.contains('maquina') || e.contains('machine');
  final kettlebell = e.contains('kettlebell') || e.contains('pesa rusa');
  if (pounds) {
    return (machine || kettlebell ? 10 : 5) * _kgPerLb;
  }
  if (dumbbell) return 2;
  if (machine) return 5;
  if (kettlebell) return 4;
  return 2.5;
}
