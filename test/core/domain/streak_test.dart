import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/domain/streak.dart';
import 'package:gym_tracker/core/providers/clock_provider.dart';
import 'package:gym_tracker/core/providers/database_provider.dart';
import 'package:gym_tracker/features/history/providers/history_providers.dart';

import '../../helpers/test_env.dart';

void main() {
  // Jueves 3 de diciembre de 2026, 18:00.
  final now = DateTime(2026, 12, 3, 18);

  group('weekStreak', () {
    test('4 días por semana durante 3 semanas (incluida la actual) → 3', () {
      final sessions = [
        // Semana actual (lun 30-nov): lunes y miércoles.
        DateTime(2026, 11, 30, 19), DateTime(2026, 12, 2, 19),
        // Semana anterior (lun 23-nov): 4 días.
        DateTime(2026, 11, 23, 19), DateTime(2026, 11, 24, 19),
        DateTime(2026, 11, 26, 19), DateTime(2026, 11, 28, 11),
        // Hace dos semanas (lun 16-nov): 4 días.
        DateTime(2026, 11, 16, 19), DateTime(2026, 11, 18, 19),
        DateTime(2026, 11, 20, 19), DateTime(2026, 11, 22, 11),
      ];
      expect(weekStreak(sessions, now), 3);
      // La racha por días, en cambio, se queda en 1 (solo ayer, miércoles).
      expect(dayStreak(sessions, now), 1);
    });

    test('si la semana actual aún no tiene sesión cuenta desde la pasada', () {
      final sessions = [
        DateTime(2026, 11, 24, 19), // semana del 23-nov
        DateTime(2026, 11, 17, 19), // semana del 16-nov
      ];
      expect(weekStreak(sessions, now), 2);
    });

    test('una semana vacía corta la racha', () {
      final sessions = [
        DateTime(2026, 12, 1, 19), // semana actual
        DateTime(2026, 11, 24, 19), // semana pasada
        // semana del 16-nov vacía
        DateTime(2026, 11, 10, 19),
        DateTime(2026, 11, 3, 19),
      ];
      expect(weekStreak(sessions, now), 2);
      expect(weekStreak(const [], now), 0);
      expect(weekStreak([DateTime(2026, 11, 10)], now), 0);
    });

    test('lunes 00:00 y domingo 23:59 son los bordes de la semana', () {
      expect(weekStreak([DateTime(2026, 11, 30, 0, 0)], now), 1);
      expect(weekStreak([DateTime(2026, 11, 29, 23, 59)], now), 1); // pasada
      expect(
        weekStreak([DateTime(2026, 11, 29, 23, 59), DateTime(2026, 11, 30)], now),
        2,
      );
    });

    test('cruza los cambios de hora (marzo y octubre de 2026)', () {
      // Una sesión cada semana desde enero hasta la actual.
      final sessions = <DateTime>[];
      for (var d = DateTime(2026, 1, 7, 7, 30); d.isBefore(now); d = addDaysForTest(d, 7)) {
        sessions.add(d);
      }
      // Semanas del 5-ene al 30-nov: 48.
      expect(weekStreak(sessions, now), 48);
      // Justo alrededor del cambio de marzo: domingo 29 tarde y lunes 30
      // de madrugada son semanas distintas y consecutivas.
      final march = [DateTime(2026, 3, 29, 23), DateTime(2026, 3, 30, 0, 30)];
      expect(weekStreak(march, DateTime(2026, 4, 2)), 2);
      final october = [DateTime(2026, 10, 25, 23, 30), DateTime(2026, 10, 26, 0, 15)];
      expect(weekStreak(october, DateTime(2026, 10, 27)), 2);
    });
  });

  group('dayStreak', () {
    test('cuenta desde hoy, o desde ayer si hoy aún no hay sesión', () {
      expect(
        dayStreak([DateTime(2026, 12, 3, 8), DateTime(2026, 12, 2, 20), DateTime(2026, 12, 1, 7)], now),
        3,
      );
      expect(dayStreak([DateTime(2026, 12, 2, 20), DateTime(2026, 12, 1, 7)], now), 2);
      expect(dayStreak([DateTime(2026, 12, 1, 7)], now), 0);
    });

    test('a través del cambio de hora', () {
      final sessions = [
        DateTime(2026, 3, 28, 19),
        DateTime(2026, 3, 29, 19),
        DateTime(2026, 3, 30, 19),
      ];
      expect(dayStreak(sessions, DateTime(2026, 3, 30, 21)), 3);
      final october = [
        DateTime(2026, 10, 24, 10),
        DateTime(2026, 10, 25, 10),
        DateTime(2026, 10, 26, 10),
      ];
      expect(dayStreak(october, DateTime(2026, 10, 26, 23, 59)), 3);
    });
  });

  test('trainedWeekdaysInWeek: solo la semana lunes–domingo actual', () {
    final sessions = [
      DateTime(2026, 11, 29, 23, 59), // domingo anterior: fuera
      DateTime(2026, 11, 30, 0, 0), // lunes
      DateTime(2026, 11, 30, 19), // lunes otra vez
      DateTime(2026, 12, 2, 19), // miércoles
      DateTime(2026, 12, 6, 23, 59), // domingo
      DateTime(2026, 12, 7, 0, 0), // lunes siguiente: fuera
    ];
    expect(trainedWeekdaysInWeek(sessions, now), {1, 3, 7});
    expect(trainedWeekdaysInWeek(const [], now), isEmpty);
  });

  group('providers sobre la base de datos', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() {
      db = newTestDatabase();
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> addSession(String id, DateTime startedAt, {bool ended = true, bool deleted = false}) async {
      await db.into(db.workoutSessions).insert(
            WorkoutSessionsCompanion.insert(
              id: id,
              startedAt: startedAt,
              endedAt: Value(ended ? startedAt.add(const Duration(hours: 1)) : null),
              deletedAt: Value(deleted ? startedAt : null),
              createdAt: startedAt,
              updatedAt: startedAt,
            ),
          );
    }

    test('racha semanal, racha diaria y días entrenados esta semana', () async {
      await addSession('a', DateTime(2026, 12, 1, 19)); // martes (actual)
      await addSession('b', DateTime(2026, 12, 3, 8)); // jueves (hoy)
      await addSession('c', DateTime(2026, 11, 25, 19)); // semana pasada
      await addSession('d', DateTime(2026, 11, 18, 19)); // hace 2 semanas
      await addSession('active', DateTime(2026, 12, 2, 19), ended: false);
      await addSession('deleted', DateTime(2026, 11, 11, 19), deleted: true);

      await container.read(sessionSummariesProvider.future);
      expect(container.read(currentWeekStreakProvider).value, 3);
      expect(container.read(currentStreakProvider).value, 1);
      expect(container.read(trainedWeekdaysThisWeekProvider).value, {2, 4});
    });
  });
}

/// `addDays` de formatters, duplicado aquí para no depender de él en el
/// bucle de generación de datos.
DateTime addDaysForTest(DateTime d, int n) =>
    DateTime(d.year, d.month, d.day + n, d.hour, d.minute);
