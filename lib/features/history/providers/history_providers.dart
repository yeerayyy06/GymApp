import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/domain/muscle_group.dart';
import '../../../core/domain/pr.dart';
import '../../../core/domain/streak.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/rest_weeks_provider.dart';
import '../../../core/utils/formatters.dart';
import '../data/history_models.dart';
import '../data/history_repository.dart';

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  return HistoryRepository(
    database: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  );
});

final sessionSummariesProvider =
    StreamProvider<List<SessionSummary>>((ref) {
  return ref.watch(historyRepositoryProvider).watchSessionSummaries();
});

final selectedDayProvider = StateProvider<DateTime?>((ref) => null);

final workoutDaysProvider = Provider<AsyncValue<Set<DateTime>>>((ref) {
  return ref.watch(sessionSummariesProvider).whenData((summaries) {
    return summaries
        .map((s) => startOfDay(s.session.startedAt))
        .toSet();
  });
});

final filteredSessionSummariesProvider =
    Provider<AsyncValue<List<SessionSummary>>>((ref) {
  final summariesAsync = ref.watch(sessionSummariesProvider);
  final selected = ref.watch(selectedDayProvider);
  return summariesAsync.whenData((summaries) {
    if (selected == null) return summaries;
    return summaries
        .where((s) => startOfDay(s.session.startedAt) == selected)
        .toList(growable: false);
  });
});

final historyStatsProvider = StreamProvider<HistoryStats>((ref) {
  return ref.watch(historyRepositoryProvider).watchHistoryStats();
});

final sessionDetailProvider =
    StreamProvider.family<SessionDetail?, String>((ref, sessionId) {
  return ref.watch(historyRepositoryProvider).watchSessionDetail(sessionId);
});

final allTimePRsProvider =
    StreamProvider<Map<String, ExercisePRs>>((ref) {
  return ref.watch(historyRepositoryProvider).watchAllTimePRs();
});

final exerciseHistoryProvider =
    StreamProvider.family<ExerciseHistory?, String>((ref, exerciseId) {
  return ref.watch(historyRepositoryProvider).watchExerciseHistory(exerciseId);
});

/// Series que batieron un récord en su momento: `setId → {PrKind}`.
/// Úsalo para las insignias PESO / 1RM del detalle de sesión y del
/// historial por ejercicio (en lugar de comparar con [allTimePRsProvider],
/// que marcaría todas las series que empatan con la mejor marca actual).
final prEventsProvider = StreamProvider<Map<String, Set<PrKind>>>((ref) {
  return ref.watch(historyRepositoryProvider).watchPrEvents();
});

final recentPRsProvider = StreamProvider<List<PrEvent>>((ref) {
  return ref.watch(historyRepositoryProvider).watchRecentPRs(limit: 10);
});

final nearPRsProvider = StreamProvider<List<NearPR>>((ref) {
  return ref.watch(historyRepositoryProvider).watchExercisesNearPR();
});

/// Mapa fecha (startOfDay) → volumen total acumulado de todas las
/// sesiones completadas ese día. Calculado a partir de
/// sessionSummariesProvider.
final dailyVolumeProvider =
    Provider<AsyncValue<Map<DateTime, double>>>((ref) {
  final asyncSums = ref.watch(sessionSummariesProvider);
  return asyncSums.whenData((sums) {
    final byDay = <DateTime, double>{};
    for (final s in sums) {
      final day = startOfDay(s.session.startedAt);
      byDay[day] = (byDay[day] ?? 0) + s.totalVolumeKg;
    }
    return byDay;
  });
});

/// Volumen agregado por mes (últimos 6 meses).
final monthlyVolumeProvider =
    Provider<AsyncValue<List<({DateTime monthStart, double volume})>>>((ref) {
  final asyncSums = ref.watch(sessionSummariesProvider);
  final now = ref.watch(clockProvider)();
  return asyncSums.whenData((sums) {
    final thisMonth = DateTime(now.year, now.month);
    final months = List.generate(6, (i) {
      return DateTime(thisMonth.year, thisMonth.month - (5 - i));
    });
    final byMonth = <DateTime, double>{};
    for (final s in sums) {
      final m = DateTime(s.session.startedAt.year, s.session.startedAt.month);
      byMonth[m] = (byMonth[m] ?? 0) + s.totalVolumeKg;
    }
    return months
        .map((m) => (monthStart: m, volume: byMonth[m] ?? 0.0))
        .toList(growable: false);
  });
});

/// Volumen agregado por semana (últimas 8 semanas, lunes-domingo).
final weeklyVolumeProvider =
    Provider<AsyncValue<List<({DateTime weekStart, double volume})>>>((ref) {
  final asyncSums = ref.watch(sessionSummariesProvider);
  final now = ref.watch(clockProvider)();
  return asyncSums.whenData((sums) {
    final thisWeekStart = startOfWeek(now);
    final weeks = List.generate(8, (i) {
      return addDays(thisWeekStart, -7 * (7 - i));
    });
    final byWeek = <DateTime, double>{};
    for (final s in sums) {
      final w = startOfWeek(s.session.startedAt);
      byWeek[w] = (byWeek[w] ?? 0) + s.totalVolumeKg;
    }
    return weeks
        .map((w) => (weekStart: w, volume: byWeek[w] ?? 0.0))
        .toList(growable: false);
  });
});

/// Racha actual en DÍAS: días de calendario consecutivos con alguna sesión
/// terminada, desde hoy hacia atrás (si hoy no hay sesión, mira a partir de
/// ayer para no romper la racha de buena mañana). Cuenta también las
/// sesiones sin peso (dominadas a 0 kg, etc.).
final currentStreakProvider = Provider<AsyncValue<int>>((ref) {
  final asyncSums = ref.watch(sessionSummariesProvider);
  final clock = ref.watch(clockProvider);
  return asyncSums.whenData(
    (sums) => dayStreak(sums.map((s) => s.session.startedAt), clock()),
  );
});

/// Racha actual en SEMANAS: semanas lunes–domingo consecutivas con al menos
/// una sesión terminada. Cuenta desde la semana actual si ya tiene sesión;
/// si no, desde la semana pasada (entrenar 4 días/semana mantiene la racha).
final currentWeekStreakProvider = Provider<AsyncValue<int>>((ref) {
  final asyncSums = ref.watch(sessionSummariesProvider);
  final clock = ref.watch(clockProvider);
  return asyncSums.whenData(
    (sums) => weekStreak(sums.map((s) => s.session.startedAt), clock()),
  );
});

/// Racha semanal completa: actual, mejor, semanas activas, recuperación
/// pendiente y estado de las últimas 12 semanas (con semanas de descanso).
final streakSummaryProvider = Provider<AsyncValue<StreakSummary>>((ref) {
  final asyncSums = ref.watch(sessionSummariesProvider);
  final rest = ref.watch(restWeeksProvider);
  final clock = ref.watch(clockProvider);
  return asyncSums.whenData(
    (sums) => computeStreakSummary(
      sums.map((s) => s.session.startedAt),
      clock(),
      restWeeks: rest,
    ),
  );
});

/// Días de la semana actual (lunes–domingo) con alguna sesión terminada,
/// como números de [DateTime.weekday] (1 = lunes … 7 = domingo).
final trainedWeekdaysThisWeekProvider =
    Provider<AsyncValue<Set<int>>>((ref) {
  final asyncSums = ref.watch(sessionSummariesProvider);
  final clock = ref.watch(clockProvider);
  return asyncSums.whenData(
    (sums) => trainedWeekdaysInWeek(
      sums.map((s) => s.session.startedAt),
      clock(),
    ),
  );
});

final muscleVolumeWindowProvider = StateProvider<int>((_) => 7);

final volumeByMuscleProvider =
    StreamProvider<Map<MuscleGroup, double>>((ref) {
  final days = ref.watch(muscleVolumeWindowProvider);
  return ref
      .watch(historyRepositoryProvider)
      .watchVolumeByMuscleGroup(days: days);
});

typedef PreviousExerciseResult = ({
  DateTime sessionStartedAt,
  List<LoggedSetRow> sets,
})?;

/// Series COMPLETADAS de la última sesión terminada con ese ejercicio.
final previousExerciseSetsProvider = FutureProvider.family<
    PreviousExerciseResult,
    ({String exerciseId, String? excludingSessionId})>((ref, args) {
  return ref.watch(historyRepositoryProvider).getPreviousExerciseSets(
        exerciseId: args.exerciseId,
        excludingSessionId: args.excludingSessionId,
      );
});
