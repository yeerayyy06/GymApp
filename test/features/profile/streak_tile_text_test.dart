import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/domain/streak.dart';
import 'package:gym_tracker/features/profile/widgets/streak_sheet.dart';

DateTime d(int m, int day) => DateTime(2026, m, day, 19);

void main() {
  final now = DateTime(2026, 12, 3, 18);

  test('sin historial invita a empezar, sin mostrar 0', () {
    final t = streakTileText(computeStreakSummary(const [], now));
    expect(t.value, '—');
    expect(t.title, 'Racha');
  });

  test('racha activa con la semana pasada recuperable', () {
    final t = streakTileText(
      computeStreakSummary([d(11, 2), d(11, 10), d(11, 17), d(12, 1)], now),
    );
    expect(t.value, '4');
    expect(t.unit, 'semanas');
    expect(t.caption, contains('recupera'));
  });

  test('racha rota: muestra constancia y la mejor racha, nunca 0', () {
    final t = streakTileText(
      computeStreakSummary([d(10, 5), d(10, 12), d(10, 19)], now),
    );
    expect(t.title, 'Constancia');
    expect(t.value, '3');
    expect(t.unit, 'de 12 semanas');
    expect(t.caption, 'Mejor racha: 3 semanas');
  });
}
