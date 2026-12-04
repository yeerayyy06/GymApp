import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/domain/streak.dart';
import '../../../core/providers/rest_weeks_provider.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../history/providers/history_providers.dart';

/// Detalle de la racha semanal: cómo va, cómo se recupera una semana y
/// qué semanas se marcan como descanso.
Future<void> showStreakSheet(BuildContext context) {
  final height = MediaQuery.of(context).size.height * 0.82;
  return showGlassSheet<void>(
    context: context,
    builder: (_) => SizedBox(height: height, child: const _StreakSheet()),
  );
}

/// Texto para la tarjeta de Perfil. Nunca muestra una racha "rota": si no
/// hay racha activa enseña la constancia de las últimas 12 semanas.
({String title, String value, String? unit, String caption}) streakTileText(
  StreakSummary? s,
) {
  if (s == null || !s.hasHistory) {
    return (
      title: 'Racha',
      value: '—',
      unit: null,
      caption: 'Entrena esta semana para empezar',
    );
  }
  if (s.current > 0) {
    final n = s.sessionsToRecover;
    return (
      title: 'Racha',
      value: '${s.current}',
      unit: s.current == 1 ? 'semana' : 'semanas',
      caption: n > 0
          ? '$n ${n == 1 ? 'sesión más recupera' : 'sesiones recuperan'} la semana pasada'
          : s.thisWeekCounts
              ? 'Esta semana ya cuenta'
              : 'Entrena esta semana para sumar otra',
    );
  }
  return (
    title: 'Constancia',
    value: '${s.activeWeeksLast12}',
    unit: 'de 12 semanas',
    caption: s.best > 0
        ? 'Mejor racha: ${s.best} ${s.best == 1 ? 'semana' : 'semanas'}'
        : 'Entrena esta semana para empezar una racha',
  );
}

class _StreakSheet extends ConsumerWidget {
  const _StreakSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final s = ref.watch(streakSummaryProvider).valueOrNull;
    if (s == null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      children: [
        Text('Racha semanal', style: text.titleLarge),
        const SizedBox(height: 14),
        AppCard(
          color: AppColors.surface2,
          child: StatRow(
            stats: [
              StatItem('Actual', '${s.current}'),
              StatItem('Mejor', '${s.best}'),
              StatItem('Activas', '${s.activeWeeksLast12}/12'),
            ],
          ),
        ),
        if (s.sessionsToRecover > 0) ...[
          const SizedBox(height: 10),
          AppCard(
            color: AppColors.orange.withValues(alpha: 0.14),
            child: Row(
              children: [
                const Icon(Icons.replay_rounded, color: AppColors.orange),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.sessionsToRecover == 1
                        ? 'Con 1 sesión más esta semana recuperas la semana pasada.'
                        : 'Con ${s.sessionsToRecover} sesiones esta semana recuperas la semana pasada.',
                    style: text.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'Cada semana con al menos un entreno suma. Si una semana se queda '
          'sin entrenos, la recuperas con $sessionsToRepairWeek sesiones la '
          'semana siguiente. Las semanas de descanso (descarga, viaje o '
          'enfermedad) no rompen la racha.',
          style: text.bodySmall,
        ),
        const SizedBox(height: 22),
        Text('Últimas semanas', style: text.titleMedium),
        const SizedBox(height: 8),
        for (var i = 0; i < 8 && i < s.weeks.length; i++)
          _WeekRow(record: s.weeks[i], index: i),
      ],
    );
  }
}

class _WeekRow extends ConsumerWidget {
  const _WeekRow({required this.record, required this.index});

  final WeekRecord record;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final w = record;
    final (label, color, icon) = switch (w.status) {
      WeekStatus.trained => (
          '${w.sessions} ${w.sessions == 1 ? 'entreno' : 'entrenos'}',
          AppColors.green,
          Icons.check_circle_rounded,
        ),
      WeekStatus.repaired => (
          'Recuperada',
          AppColors.blue,
          Icons.replay_circle_filled_rounded,
        ),
      WeekStatus.rest => (
          'Descanso',
          AppColors.purple,
          Icons.pause_circle_filled_rounded,
        ),
      WeekStatus.recoverable => (
          'Recuperable',
          AppColors.orange,
          Icons.timelapse_rounded,
        ),
      WeekStatus.missed => (
          'Sin entrenos',
          AppColors.label3,
          Icons.circle_outlined,
        ),
      WeekStatus.inProgress => (
          'En curso',
          AppColors.label3,
          Icons.radio_button_unchecked_rounded,
        ),
    };
    // Solo se puede declarar descanso en semanas recientes sin entrenos.
    final canToggleRest = index < 4 && w.sessions == 0;
    final isRest = w.status == WeekStatus.rest;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  index == 0
                      ? 'Esta semana'
                      : index == 1
                          ? 'Semana pasada'
                          : 'Semana del ${shortDate(w.weekStart)}',
                  style: text.bodyLarge,
                ),
                Text(label, style: text.labelMedium?.copyWith(color: color)),
              ],
            ),
          ),
          if (canToggleRest)
            TextButton(
              onPressed: () =>
                  ref.read(restWeeksProvider.notifier).toggle(w.weekStart),
              style: TextButton.styleFrom(
                foregroundColor: isRest ? AppColors.label2 : AppColors.purple,
                minimumSize: const Size(0, 36),
              ),
              child: Text(isRest ? 'Quitar descanso' : 'Marcar descanso'),
            ),
        ],
      ),
    );
  }
}
