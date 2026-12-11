import 'package:flutter_test/flutter_test.dart';

import 'package:gym_tracker/core/domain/progress_finding.dart';
import 'package:gym_tracker/core/domain/year_review.dart';

void main() {
  final now = DateTime(2026, 12, 11, 20);

  ReviewSet set(String exercise, DateTime day, double kg, int reps) =>
      ReviewSet(
        sessionId: '${exercise}_${day.toIso8601String()}',
        sessionStart: day,
        sessionEnd: day.add(const Duration(hours: 1)),
        exerciseId: exercise,
        exerciseName: exercise == 'bench' ? 'Press de banca' : 'Sentadilla',
        weightKg: kg,
        reps: reps,
      );

  test('elige el ejercicio con más ganancia de 1RM estimado', () {
    final finding = bestProgress([
      set('bench', DateTime(2026, 9, 25, 19), 62.5, 6),
      set('bench', DateTime(2026, 10, 30, 19), 66, 6),
      set('bench', DateTime(2026, 12, 4, 19), 68, 8),
      set('bench', DateTime(2026, 12, 11, 19), 70.5, 6),
      set('squat', DateTime(2026, 9, 26, 19), 95, 5),
      set('squat', DateTime(2026, 11, 1, 19), 97.5, 5),
      set('squat', DateTime(2026, 12, 8, 19), 100, 5),
    ], now)!;
    expect(finding.exerciseId, 'bench');
    // 62,5 × 6 → 75 kg; lo mejor de las dos últimas: 68 × 8 → 86,1 kg.
    expect(finding.fromKg, closeTo(75, 0.01));
    expect(finding.toKg, closeTo(86.13, 0.01));
    expect(finding.points, hasLength(4));
    expect(finding.weeks, 11);
  });

  test('ignora series fuera de la ventana, sin carga o de más de 12 reps', () {
    final finding = bestProgress([
      set('bench', DateTime(2026, 6, 1, 19), 40, 6),
      set('bench', DateTime(2026, 10, 2, 19), 60, 20),
      set('bench', DateTime(2026, 10, 9, 19), 0, 10),
      set('bench', DateTime(2026, 11, 6, 19), 70, 5),
    ], now);
    expect(finding, isNull);
  });

  test('sin ganancia de al menos 1 kg no hay titular', () {
    final finding = bestProgress([
      set('bench', DateTime(2026, 11, 1, 19), 70, 5),
      set('bench', DateTime(2026, 11, 15, 19), 70, 5),
      set('bench', DateTime(2026, 12, 1, 19), 70, 5),
    ], now);
    expect(finding, isNull);
  });
}
