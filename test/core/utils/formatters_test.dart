import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/utils/formatters.dart';

/// Estas pruebas deben pasar igual con `TZ=Europe/Madrid` (donde el
/// 29-03-2026 y el 25-10-2026 hay cambio de hora y un "día" dura 23 o 25 h)
/// que en UTC. Con Madrid demuestran que el cálculo es de calendario.
void main() {
  group('calendarDaysBetween', () {
    test('ignora la hora del día', () {
      expect(
        calendarDaysBetween(DateTime(2026, 12, 1, 23, 59), DateTime(2026, 12, 2, 0, 1)),
        1,
      );
      expect(
        calendarDaysBetween(DateTime(2026, 12, 1, 0, 1), DateTime(2026, 12, 1, 23, 59)),
        0,
      );
      expect(
        calendarDaysBetween(DateTime(2026, 12, 3), DateTime(2026, 12, 1)),
        -2,
      );
    });

    test('martes 19:22 → jueves 18:00 son 2 días (no 1)', () {
      final tuesday = DateTime(2026, 12, 1, 19, 22);
      final thursday = DateTime(2026, 12, 3, 18, 0);
      expect(tuesday.weekday, DateTime.tuesday);
      expect(thursday.weekday, DateTime.thursday);
      // El fallo original: bloques de 24 h truncados.
      expect(thursday.difference(tuesday).inDays, 1);
      expect(calendarDaysBetween(tuesday, thursday), 2);
    });

    test('cruza los cambios de hora de 2026 sin descuadrarse', () {
      // Entrada en horario de verano (domingo 29-03, el día dura 23 h).
      expect(calendarDaysBetween(DateTime(2026, 3, 29), DateTime(2026, 3, 30)), 1);
      expect(calendarDaysBetween(DateTime(2026, 3, 28, 12), DateTime(2026, 3, 30, 1)), 2);
      // Salida (domingo 25-10, el día dura 25 h).
      expect(calendarDaysBetween(DateTime(2026, 10, 25), DateTime(2026, 10, 26)), 1);
      expect(calendarDaysBetween(DateTime(2026, 10, 25, 23, 30), DateTime(2026, 10, 26, 0, 10)), 1);
      // Un año entero, con los dos cambios dentro.
      expect(calendarDaysBetween(DateTime(2026, 1, 1), DateTime(2026, 12, 31)), 364);
      expect(calendarDaysBetween(DateTime(2026, 1, 1), DateTime(2027, 1, 1)), 365);
    });

    test('un DateTime UTC se interpreta en hora local', () {
      final local = DateTime(2026, 6, 15, 12);
      expect(calendarDaysBetween(local.toUtc(), local), 0);
    });
  });

  group('addDays', () {
    test('medianoche + 1 día es la medianoche siguiente aunque cambie la hora', () {
      expect(addDays(DateTime(2026, 3, 29), 1), DateTime(2026, 3, 30));
      expect(addDays(DateTime(2026, 3, 29), 1).hour, 0);
      expect(addDays(DateTime(2026, 10, 25), 1), DateTime(2026, 10, 26));
      expect(addDays(DateTime(2026, 10, 25), 1).hour, 0);
      expect(addDays(DateTime(2026, 3, 30), -1), DateTime(2026, 3, 29));
    });

    test('Duration(days: 1) sí se descuadra con horario de verano', () {
      final naive = DateTime(2026, 3, 29).add(const Duration(days: 1));
      final hasDst = naive.hour != 0; // true en Europe/Madrid, false en UTC
      if (hasDst) {
        expect(naive, isNot(DateTime(2026, 3, 30)));
      }
      expect(addDays(DateTime(2026, 3, 29), 1), DateTime(2026, 3, 30));
    });

    test('conserva la hora de reloj y normaliza meses y años', () {
      expect(addDays(DateTime(2026, 3, 28, 19, 22), 2), DateTime(2026, 3, 30, 19, 22));
      expect(addDays(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 1));
      expect(addDays(DateTime(2026, 12, 31, 8), 1), DateTime(2027, 1, 1, 8));
      expect(addDays(DateTime(2028, 3, 1), -1), DateTime(2028, 2, 29));
      expect(addDays(DateTime(2026, 5, 10), 0), DateTime(2026, 5, 10));
    });

    test('UTC sigue siendo UTC', () {
      final r = addDays(DateTime.utc(2026, 3, 29, 1, 30), 1);
      expect(r.isUtc, isTrue);
      expect(r, DateTime.utc(2026, 3, 30, 1, 30));
    });
  });

  group('relativeDayLabel', () {
    final now = DateTime(2026, 12, 3, 18, 0); // jueves

    String ago(int days, {int hour = 12}) {
      final d = addDays(DateTime(now.year, now.month, now.day, hour), -days);
      return relativeDayLabel(d, now);
    }

    test('martes 19:22 visto el jueves 18:00 → Hace 2 días', () {
      expect(relativeDayLabel(DateTime(2026, 12, 1, 19, 22), now), 'Hace 2 días');
    });

    test('hoy, ayer y días', () {
      expect(ago(0), 'Hoy');
      expect(ago(0, hour: 23), 'Hoy');
      expect(ago(1), 'Ayer');
      expect(relativeDayLabel(DateTime(2026, 12, 2, 23, 59), DateTime(2026, 12, 3, 0, 1)), 'Ayer');
      expect(ago(2), 'Hace 2 días');
      expect(ago(6), 'Hace 6 días');
    });

    test('semanas (7–29 días)', () {
      expect(ago(7), 'Hace 1 semana');
      expect(ago(13), 'Hace 1 semana');
      expect(ago(14), 'Hace 2 semanas');
      expect(ago(21), 'Hace 3 semanas');
      expect(ago(29), 'Hace 4 semanas');
    });

    test('meses (30–364 días)', () {
      expect(ago(30), 'Hace 1 mes');
      expect(ago(59), 'Hace 1 mes');
      expect(ago(60), 'Hace 2 meses');
      expect(ago(200), 'Hace 6 meses');
      expect(ago(364), 'Hace 12 meses');
    });

    test('años', () {
      expect(ago(365), 'Hace 1 año');
      expect(ago(729), 'Hace 1 año');
      expect(ago(730), 'Hace 2 años');
    });

    test('fechas futuras', () {
      expect(relativeDayLabel(DateTime(2026, 12, 4, 9), now), 'Mañana');
      expect(relativeDayLabel(DateTime(2026, 12, 6), now), 'En 3 días');
    });

    test('a través del cambio de hora', () {
      // Domingo 29-03 00:30 visto el lunes 30-03 00:10: menos de 24 h reales
      // en Madrid, pero es "ayer".
      expect(relativeDayLabel(DateTime(2026, 3, 29, 0, 30), DateTime(2026, 3, 30, 0, 10)), 'Ayer');
      expect(relativeDayLabel(DateTime(2026, 10, 24, 23), DateTime(2026, 10, 26, 0, 30)), 'Hace 2 días');
    });
  });

  group('formatRelativeDate', () {
    test('usa días de calendario', () {
      expect(formatRelativeDate(DateTime(2026, 12, 3, 8), DateTime(2026, 12, 3, 22)), 'Hoy');
      expect(formatRelativeDate(DateTime(2026, 12, 2, 23), DateTime(2026, 12, 3, 1)), 'Ayer');
      expect(formatRelativeDate(DateTime(2026, 12, 1, 19, 22), DateTime(2026, 12, 3, 18)), 'martes');
      // Con DST el viejo `today.difference(target).inDays` daba 0 ("Hoy").
      expect(formatRelativeDate(DateTime(2026, 3, 29, 10), DateTime(2026, 3, 30, 9)), 'Ayer');
    });
  });

  group('startOfWeek', () {
    void expectMondayMidnight(DateTime d, DateTime expected) {
      final s = startOfWeek(d);
      expect(s, expected, reason: 'startOfWeek($d)');
      expect(s.weekday, DateTime.monday);
      expect(s.hour, 0);
      expect(s.minute, 0);
    }

    test('semana del cambio a horario de verano (23–29 mar 2026)', () {
      for (var day = 23; day <= 29; day++) {
        expectMondayMidnight(DateTime(2026, 3, day, 23, 59), DateTime(2026, 3, 23));
        expectMondayMidnight(DateTime(2026, 3, day, 0, 0), DateTime(2026, 3, 23));
      }
      // Lunes siguiente: semana nueva, a medianoche exacta (no a la 01:00).
      for (var day = 30; day <= 31; day++) {
        expectMondayMidnight(DateTime(2026, 3, day, 8), DateTime(2026, 3, 30));
      }
      for (var day = 1; day <= 5; day++) {
        expectMondayMidnight(DateTime(2026, 4, day, 8), DateTime(2026, 3, 30));
      }
    });

    test('semana del cambio a horario de invierno (19–25 oct 2026)', () {
      for (var day = 19; day <= 25; day++) {
        expectMondayMidnight(DateTime(2026, 10, day, 12), DateTime(2026, 10, 19));
      }
      expectMondayMidnight(DateTime(2026, 10, 25, 23, 30), DateTime(2026, 10, 19));
      expectMondayMidnight(DateTime(2026, 10, 26, 0, 0), DateTime(2026, 10, 26));
      expectMondayMidnight(DateTime(2026, 11, 1, 23, 59), DateTime(2026, 10, 26));
    });

    test('todo 2026: lunes a medianoche y como mucho 6 días antes', () {
      for (var d = DateTime(2026, 1, 1, 13); d.year == 2026; d = addDays(d, 1)) {
        final s = startOfWeek(d);
        expect(s.weekday, DateTime.monday, reason: '$d');
        expect(s.hour, 0, reason: '$d');
        expect(calendarDaysBetween(s, d), d.weekday - 1, reason: '$d');
      }
    });

    test('semanas consecutivas con addDays(-7) cruzando los dos cambios', () {
      var week = startOfWeek(DateTime(2026, 11, 2));
      final seen = <DateTime>{};
      for (var i = 0; i < 52; i++) {
        expect(week.weekday, DateTime.monday);
        expect(week.hour, 0);
        expect(startOfWeek(addDays(week, 3)), week);
        seen.add(week);
        week = addDays(week, -7);
      }
      expect(seen.length, 52);
    });
  });
}
