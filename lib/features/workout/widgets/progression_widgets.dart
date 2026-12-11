import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/domain/progression.dart';
import '../../../core/services/settings_service.dart';
import '../../../core/utils/weight_format.dart';
import '../../../shared/widgets/segmented_control.dart';

/// Texto de la pista de progresión que va bajo el nombre del ejercicio.
String progressionHintText(ProgressionSuggestion s, WeightUnit unit) {
  final weight = s.uniformWeightKg;
  final raise = weight == null
      ? 'Sube ${formatWeight(s.incrementKg, unit)}'
      : 'Sube a ${formatWeight(weight, unit)}';
  switch (s.advice) {
    case ProgressionAdvice.increaseAtTop:
      return '$raise: llegaste a ${s.repsMax} en todas';
    case ProgressionAdvice.increaseByReserve:
      return '$raise: te sobraban repeticiones';
    case ProgressionAdvice.holdAfterFailure:
      final hold = weight == null
          ? 'Mantén el peso'
          : 'Mantén ${formatWeight(weight, unit)}';
      return '$hold: la última serie fue al fallo';
    case ProgressionAdvice.addReps:
      return 'Busca ${s.repsMax} reps en todas para subir peso';
    case ProgressionAdvice.addRepsBodyweight:
      return 'Busca una repetición más en cada serie';
  }
}

/// Pista de la doble progresión: qué toca hoy y por qué. Al tocarla se
/// cambia el salto de peso del ejercicio.
class ProgressionHint extends StatelessWidget {
  const ProgressionHint({
    super.key,
    required this.suggestion,
    required this.unit,
    required this.onTap,
  });

  final ProgressionSuggestion suggestion;
  final WeightUnit unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (suggestion.advice) {
      ProgressionAdvice.increaseAtTop || ProgressionAdvice.increaseByReserve =>
        (Icons.trending_up_rounded, AppColors.readyText),
      ProgressionAdvice.holdAfterFailure => (
        Icons.pause_rounded,
        AppColors.orange,
      ),
      ProgressionAdvice.addReps || ProgressionAdvice.addRepsBodyweight => (
        Icons.add_rounded,
        AppColors.label2,
      ),
    };
    final label = progressionHintText(suggestion, unit);
    return Semantics(
      button: true,
      label: 'Progresión: $label',
      hint: 'Cambia el salto de peso',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 8, right: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pregunta opcional tras la última serie de trabajo: cuántas repeticiones
/// más se podían hacer (RIR). Ajusta la sugerencia de la próxima vez.
class RirPrompt extends StatelessWidget {
  const RirPrompt({
    super.key,
    required this.rpe,
    required this.onChanged,
    required this.onDismiss,
  });

  /// RPE ya guardado en la serie (null si aún no se ha contestado).
  final double? rpe;

  /// RIR elegido (4 = "4+"), o null al volver a tocar el marcado.
  final ValueChanged<int?> onChanged;
  final VoidCallback onDismiss;

  static const _options = {0: '0', 1: '1', 2: '2', 3: '3', 4: '4+'};

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final current = rpe == null ? null : rirFromRpe(rpe!).round().clamp(0, 4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 6, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  current == null
                      ? 'Última serie: ¿cuántas más podías hacer?'
                      : current == 0
                      ? 'Última serie: al fallo'
                      : 'Última serie: te quedaban ${_options[current]}',
                  style: text.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (current == null)
                Semantics(
                  button: true,
                  label: 'Omitir pregunta',
                  excludeSemantics: true,
                  onTap: onDismiss,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onDismiss,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 2, 2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.label3,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            container: true,
            label: 'Repeticiones en reserva',
            child: SegmentedControl<int>(
              segments: _options,
              selected: current,
              onChanged: (rir) => onChanged(rir == current ? null : rir),
            ),
          ),
        ],
      ),
    );
  }
}
