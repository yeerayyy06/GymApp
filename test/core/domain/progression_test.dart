import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/domain/progression.dart';

List<ProgressionSet> sets(List<List<num>> raw, {double? lastRpe}) => [
  for (var i = 0; i < raw.length; i++)
    (
      weightKg: raw[i][0].toDouble(),
      reps: raw[i][1].toInt(),
      rpe: i == raw.length - 1 ? lastRpe : null,
    ),
];

ProgressionSuggestion suggest(
  List<List<num>> raw, {
  double? lastRpe,
  int min = 8,
  int max = 12,
  double increment = 2.5,
}) => suggestProgression(
  previous: sets(raw, lastRpe: lastRpe),
  repsMin: min,
  repsMax: max,
  incrementKg: increment,
)!;

List<(double, int)> targets(ProgressionSuggestion s) => [
  for (final t in s.targets) (t.weightKg, t.reps),
];

void main() {
  test('sin historial o sin rango no hay sugerencia', () {
    expect(
      suggestProgression(
        previous: const [],
        repsMin: 8,
        repsMax: 12,
        incrementKg: 2.5,
      ),
      isNull,
    );
    expect(
      suggestProgression(
        previous: sets([
          [60, 10],
        ]),
        repsMin: 0,
        repsMax: 0,
        incrementKg: 2.5,
      ),
      isNull,
    );
  });

  group('doble progresión', () {
    test('todas al tope: sube el salto y vuelve al mínimo', () {
      final s = suggest([
        [60, 12],
        [60, 13],
        [60, 12],
      ]);
      expect(s.advice, ProgressionAdvice.increaseAtTop);
      expect(s.increasesWeight, isTrue);
      expect(targets(s), [(62.5, 8), (62.5, 8), (62.5, 8)]);
      expect(s.uniformWeightKg, 62.5);
    });

    test('por debajo del tope: mismo peso y +1 rep, sin pasar del tope', () {
      final s = suggest([
        [60, 12],
        [60, 11],
        [60, 9],
      ]);
      expect(s.advice, ProgressionAdvice.addReps);
      expect(s.increasesWeight, isFalse);
      expect(targets(s), [(60.0, 12), (60.0, 12), (60.0, 10)]);
    });

    test('rango fijo (5–5): completar las 5 en todas para subir', () {
      expect(
        targets(
          suggest(
            [
              [100, 5],
              [100, 5],
              [100, 4],
            ],
            min: 5,
            max: 5,
          ),
        ),
        [(100.0, 5), (100.0, 5), (100.0, 5)],
      );
      expect(
        targets(
          suggest(
            [
              [100, 5],
              [100, 5],
              [100, 5],
            ],
            min: 5,
            max: 5,
          ),
        ),
        [(102.5, 5), (102.5, 5), (102.5, 5)],
      );
    });

    test('rango invertido se normaliza', () {
      final s = suggest(
        [
          [60, 12],
        ],
        min: 12,
        max: 8,
      );
      expect((s.repsMin, s.repsMax), (8, 12));
      expect(targets(s), [(62.5, 8)]);
    });

    test('pirámide: cada serie sube su propio peso', () {
      final s = suggest([
        [60, 12],
        [62.5, 12],
      ]);
      expect(targets(s), [(62.5, 8), (65.0, 8)]);
      expect(s.uniformWeightKg, isNull);
    });

    test('targetFor repite el último objetivo si hoy hay más series', () {
      final s = suggest([
        [60, 10],
        [62.5, 8],
      ]);
      expect(s.targetFor(0), (weightKg: 60.0, reps: 11));
      expect(s.targetFor(1), (weightKg: 62.5, reps: 9));
      expect(s.targetFor(5), (weightKg: 62.5, reps: 9));
    });
  });

  group('RIR de la última serie', () {
    test('al fallo (RPE 10) en el tope: mantiene el peso', () {
      final s = suggest([
        [60, 12],
        [60, 12],
        [60, 13],
      ], lastRpe: 10);
      expect(s.advice, ProgressionAdvice.holdAfterFailure);
      expect(s.increasesWeight, isFalse);
      expect(targets(s), [(60.0, 12), (60.0, 12), (60.0, 12)]);
    });

    test('con reserva en el tope: sube igual', () {
      expect(
        suggest([
          [60, 12],
          [60, 12],
        ], lastRpe: 9).advice,
        ProgressionAdvice.increaseAtTop,
      );
    });

    test('reps + RIR por encima del tope: sube aunque no llegara', () {
      final s = suggest([
        [60, 12],
        [60, 11],
        [60, 10],
      ], lastRpe: 7); // RIR 3 → 13 posibles
      expect(s.advice, ProgressionAdvice.increaseByReserve);
      expect(targets(s), [(62.5, 8), (62.5, 8), (62.5, 8)]);
    });

    test('reps + RIR justo en el tope: todavía no', () {
      final s = suggest([
        [60, 11],
        [60, 10],
        [60, 10],
      ], lastRpe: 8); // RIR 2 → 12
      expect(s.advice, ProgressionAdvice.addReps);
      expect(targets(s), [(60.0, 12), (60.0, 11), (60.0, 11)]);
    });

    test(
      'al fallo por debajo del tope: sigue sumando reps, nunca sube peso',
      () {
        final s = suggest([
          [60, 11],
          [60, 11],
          [60, 13],
        ], lastRpe: 10);
        expect(s.advice, ProgressionAdvice.addReps);
        expect(targets(s), [(60.0, 12), (60.0, 12), (60.0, 12)]);
      },
    );
  });

  group('peso corporal', () {
    test('sin carga solo suma reps, también pasado el tope', () {
      final s = suggest([
        [0, 12],
        [0, 12],
        [0, 11],
      ]);
      expect(s.advice, ProgressionAdvice.addRepsBodyweight);
      expect(targets(s), [(0.0, 13), (0.0, 13), (0.0, 12)]);
    });

    test('series sin carga mezcladas con lastradas no ganan peso', () {
      final s = suggest([
        [0, 12],
        [10, 12],
      ]);
      expect(s.advice, ProgressionAdvice.increaseAtTop);
      expect(targets(s), [(0.0, 13), (12.5, 8)]);
      expect(s.uniformWeightKg, 12.5);
    });
  });

  test('salto por defecto según el material', () {
    expect(defaultIncrementKg('Barra'), 2.5);
    expect(defaultIncrementKg('Mancuernas'), 2);
    expect(defaultIncrementKg('Máquina'), 5);
    expect(defaultIncrementKg('maquina de poleas'), 5);
    expect(defaultIncrementKg('Polea'), 2.5);
    expect(defaultIncrementKg('Kettlebell'), 4);
    expect(defaultIncrementKg(null), 2.5);
    expect(defaultIncrementKg('Barra', pounds: true), closeTo(2.268, 0.001));
    expect(defaultIncrementKg('Máquina', pounds: true), closeTo(4.536, 0.001));
  });

  test('RIR ↔ RPE y cómo se muestra', () {
    expect(rpeFromRir(0), 10);
    expect(rpeFromRir(4), 6);
    expect(rirFromRpe(11), 0);
    expect(formatRir(10), '0');
    expect(formatRir(8), '2');
    expect(formatRir(7.5), '2,5');
    expect(formatRir(9.5), '0,5');
    expect(formatRir(6), '4+');
    expect(formatRir(5), '4+');
  });
}
