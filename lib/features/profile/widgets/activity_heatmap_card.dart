import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/widgets/app_card.dart';
import '../../history/providers/history_providers.dart';

/// Mapa de actividad de las últimas 16 semanas: una columna por semana,
/// intensidad según el volumen del día.
class ActivityHeatmapCard extends ConsumerWidget {
  const ActivityHeatmapCard({super.key});

  static const _weeks = 16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final byDay = ref.watch(dailyVolumeProvider).valueOrNull ?? const {};
    final now = ref.watch(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final accent = Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    final firstMonday = mondayOf(today);
    final start = DateTime(
        firstMonday.year, firstMonday.month, firstMonday.day - (_weeks - 1) * 7);
    final maxVol = byDay.values.fold<double>(0, (a, b) => a > b ? a : b);
    var trainedDays = 0;
    for (final d in byDay.keys) {
      if (!d.isBefore(start) && !d.isAfter(today)) trainedDays++;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardHeader(
              icon: Icons.grid_view_rounded,
              title: 'Actividad',
              color: accent,
              trailing: '$trainedDays días en $_weeks semanas',
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 4.0;
                const labelW = 16.0;
                final cell = ((constraints.maxWidth - labelW - gap * (_weeks - 1)) /
                        _weeks)
                    .clamp(8.0, 20.0);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: labelW,
                      child: Column(
                        children: [
                          for (var d = 0; d < 7; d++)
                            SizedBox(
                              height: cell + (d == 6 ? 0 : gap),
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: d.isEven
                                    ? Text(weekdayInitials[d],
                                        style: text.labelSmall?.copyWith(
                                            color: AppColors.label3,
                                            fontSize: 10,
                                            height: 1))
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (var w = 0; w < _weeks; w++) ...[
                      if (w > 0) const SizedBox(width: gap),
                      Column(
                        children: [
                          for (var d = 0; d < 7; d++) ...[
                            if (d > 0) const SizedBox(height: gap),
                            _cell(
                              DateTime(start.year, start.month,
                                  start.day + w * 7 + d),
                              today,
                              byDay,
                              maxVol,
                              cell,
                              accent,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Menos', style: text.labelSmall),
                const SizedBox(width: 6),
                for (final a in const [0.0, 0.35, 0.65, 1.0])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: a == 0
                            ? AppColors.fill4
                            : accent.withValues(alpha: a),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Text('Más', style: text.labelSmall),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    DateTime date,
    DateTime today,
    Map<DateTime, double> byDay,
    double maxVol,
    double size,
    Color accent,
  ) {
    final future = date.isAfter(today);
    final v = byDay[date] ?? 0;
    final Color color;
    if (future) {
      color = Colors.transparent;
    } else if (v <= 0 || maxVol <= 0) {
      color = AppColors.fill4;
    } else {
      final r = (v / maxVol).clamp(0.0, 1.0);
      color = accent.withValues(alpha: r > 0.66 ? 1.0 : r > 0.33 ? 0.65 : 0.35);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.25),
        border: date == today
            ? Border.all(color: AppColors.label2, width: 1)
            : null,
      ),
    );
  }
}
