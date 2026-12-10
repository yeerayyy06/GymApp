import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/domain/progression.dart';
import 'package:gym_tracker/core/services/settings_service.dart';
import 'package:gym_tracker/core/utils/weight_format.dart';
import 'package:gym_tracker/features/workout/widgets/progression_widgets.dart';

String hint(
  List<List<num>> raw, {
  double? lastRpe,
  WeightUnit unit = WeightUnit.kg,
  double increment = 2.5,
}) {
  final s = suggestProgression(
    previous: [
      for (var i = 0; i < raw.length; i++)
        (
          weightKg: raw[i][0].toDouble(),
          reps: raw[i][1].toInt(),
          rpe: i == raw.length - 1 ? lastRpe : null,
        ),
    ],
    repsMin: 8,
    repsMax: 12,
    incrementKg: increment,
  )!;
  return progressionHintText(s, unit);
}

void main() {
  test('textos de la pista', () {
    expect(
      hint([
        [60, 12],
        [60, 12],
      ]),
      'Sube a 62,5 kg: llegaste a 12 en todas',
    );
    expect(
      hint([
        [60, 12],
        [62.5, 12],
      ]),
      'Sube 2,5 kg: llegaste a 12 en todas',
    );
    expect(
      hint([
        [60, 12],
        [60, 10],
      ], lastRpe: 7),
      'Sube a 62,5 kg: te sobraban repeticiones',
    );
    expect(
      hint([
        [60, 12],
        [60, 12],
      ], lastRpe: 10),
      'Mantén 60 kg: la última serie fue al fallo',
    );
    expect(
      hint([
        [60, 10],
        [60, 9],
      ]),
      'Busca 12 reps en todas para subir peso',
    );
    expect(
      hint([
        [0, 10],
      ]),
      'Busca una repetición más en cada serie',
    );
  });

  test('en libras el salto es de libras redondas', () {
    final lb = WeightUnit.lbs;
    expect(
      hint(
        [
          [lb.toKg(135), 12],
          [lb.toKg(135), 12],
        ],
        unit: lb,
        increment: defaultIncrementKg('Barra', pounds: true),
      ),
      'Sube a 140 lb: llegaste a 12 en todas',
    );
  });
}
