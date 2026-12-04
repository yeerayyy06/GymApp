import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/domain/streak.dart';

DateTime d(int m, int day, [int h = 19]) => DateTime(2026, m, day, h);

void main() {
  // Jueves 3 dic 2026: la semana en curso empieza el lunes 30 nov.
  final now = d(12, 3, 18);

  test('semanas seguidas con entrenos', () {
    final s = computeStreakSummary(
      [d(11, 2), d(11, 10), d(11, 17), d(11, 24), d(12, 1)],
      now,
    );
    expect(s.current, 5);
    expect(s.best, 5);
    expect(s.activeWeeksLast12, 5);
    expect(s.thisWeekCounts, isTrue);
    expect(s.sessionsToRecover, 0);
  });

  test('la semana en curso sin sesiones no rompe la racha', () {
    final s = computeStreakSummary([d(11, 10), d(11, 17), d(11, 24)], now);
    expect(s.current, 3);
    expect(s.thisWeekCounts, isFalse);
    expect(s.weeks.first.status, WeekStatus.inProgress);
  });

  test('una semana de descanso no rompe ni suma', () {
    final s = computeStreakSummary(
      [d(11, 2), d(11, 10), d(11, 24), d(12, 1)],
      now,
      restWeeks: {d(11, 18)},
    );
    expect(s.current, 4);
    expect(s.best, 4);
    expect(s.weeks[2].status, WeekStatus.rest);
  });

  test('la semana pasada fallada se puede recuperar esta semana', () {
    final s = computeStreakSummary(
      [d(11, 2), d(11, 10), d(11, 17), d(12, 1)],
      now,
    );
    expect(s.weeks[1].status, WeekStatus.recoverable);
    expect(s.sessionsToRecover, 1);
    expect(s.current, 4);
  });

  test('dos sesiones la semana siguiente recuperan la fallada', () {
    final s = computeStreakSummary(
      [d(11, 2), d(11, 10), d(11, 17), d(12, 1), d(12, 2)],
      now,
    );
    expect(s.weeks[1].status, WeekStatus.repaired);
    expect(s.sessionsToRecover, 0);
    expect(s.current, 5);
  });

  test('racha rota: la actual es 0 pero se conserva la mejor', () {
    final s = computeStreakSummary([d(10, 5), d(10, 12), d(10, 19)], now);
    expect(s.current, 0);
    expect(s.best, 3);
    expect(s.activeWeeksLast12, 3);
    // Sin racha que salvar no se pide recuperar nada.
    expect(s.sessionsToRecover, 0);
    expect(s.hasHistory, isTrue);
  });

  test('una semana sin recuperar a tiempo corta la racha', () {
    final s = computeStreakSummary(
      [d(11, 2), d(11, 10), d(11, 24), d(12, 1)],
      now,
    );
    // La semana del 16 nov se quedó sin sesiones y la del 23 solo tuvo una.
    expect(s.weeks[2].status, WeekStatus.missed);
    expect(s.current, 2);
    expect(s.best, 2);
  });

  test('sin datos', () {
    final s = computeStreakSummary(const [], now);
    expect(s.current, 0);
    expect(s.best, 0);
    expect(s.hasHistory, isFalse);
    expect(s.sessionsToRecover, 0);
  });

  test('cruza el cambio de hora de octubre sin descuadrarse', () {
    final s = computeStreakSummary(
      [d(10, 20), d(10, 27), d(11, 3)],
      d(11, 5, 12),
    );
    expect(s.current, 3);
    expect(s.weeks.first.weekStart, DateTime(2026, 11, 2));
  });
}
