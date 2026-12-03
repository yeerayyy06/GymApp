import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/providers/settings_providers.dart';
import '../../../core/utils/weight_format.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/widgets/app_card.dart';
import '../../history/providers/history_providers.dart';

/// Volumen levantado por semana (lunes a domingo), últimas 12 semanas.
class WeeklyVolumeChart extends ConsumerWidget {
  const WeeklyVolumeChart({super.key});

  static const _weeks = 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaries = ref.watch(sessionSummariesProvider).valueOrNull ?? const [];
    final now = ref.watch(clockProvider)();
    final unit = ref.watch(settingsProvider).weightUnit;
    final accent = Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;

    final thisMonday = mondayOf(now);
    final weeks = [
      for (var i = _weeks - 1; i >= 0; i--)
        DateTime(thisMonday.year, thisMonday.month, thisMonday.day - 7 * i),
    ];
    final byWeek = <DateTime, double>{};
    for (final s in summaries) {
      final m = mondayOf(s.session.startedAt);
      byWeek[m] = (byWeek[m] ?? 0) + s.totalVolumeKg;
    }
    final values = [for (final w in weeks) byWeek[w] ?? 0.0];
    final maxV = values.fold<double>(0, (a, b) => a > b ? a : b);
    final past = values.sublist(0, _weeks - 1).where((v) => v > 0).toList();
    final avg = past.isEmpty ? 0.0 : past.reduce((a, b) => a + b) / past.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardHeader(
              icon: Icons.bar_chart_rounded,
              title: 'Volumen semanal',
              color: accent,
              trailing: '$_weeks semanas',
            ),
            const SizedBox(height: 10),
            MetricText(
              value: formatVolumeInUnit(values.last, unit).split(' ').first,
              unit: formatVolumeInUnit(values.last, unit).split(' ').last,
            ),
            Text(
              avg == 0
                  ? 'Esta semana'
                  : 'Esta semana · media ${formatVolumeInUnit(avg, unit)}',
              style: text.labelMedium,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 130,
              child: maxV == 0
                  ? Center(
                      child: Text('Aún no hay volumen registrado',
                          style: text.bodySmall),
                    )
                  : BarChart(
                      BarChartData(
                        maxY: maxV * 1.1,
                        alignment: BarChartAlignment.spaceBetween,
                        borderData: FlBorderData(show: false),
                        gridData: FlGridData(
                          show: avg > 0,
                          drawVerticalLine: false,
                          checkToShowHorizontalLine: (v) =>
                              (v - avg).abs() < maxV * 0.005,
                          horizontalInterval: avg > 0 ? avg : null,
                          getDrawingHorizontalLine: (_) => const FlLine(
                            color: AppColors.label3,
                            strokeWidth: 1,
                            dashArray: [4, 4],
                          ),
                        ),
                        titlesData: FlTitlesData(
                          leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 22,
                              getTitlesWidget: (value, meta) {
                                final i = value.toInt();
                                if (i != 0 && i != 5 && i != _weeks - 1) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    i == _weeks - 1 ? 'Esta' : shortDate(weeks[i]),
                                    style: text.labelSmall
                                        ?.copyWith(color: AppColors.label3),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barTouchData: BarTouchData(
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipColor: (_) => AppColors.surface3,
                            tooltipRoundedRadius: 10,
                            getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                              '${formatVolumeInUnit(rod.toY, unit)}\n',
                              const TextStyle(
                                color: AppColors.label,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                              children: [
                                TextSpan(
                                  text: 'Semana del ${shortDate(weeks[group.x])}',
                                  style: const TextStyle(
                                    color: AppColors.label2,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        barGroups: [
                          for (var i = 0; i < _weeks; i++)
                            BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: values[i],
                                  width: 14,
                                  color: i == _weeks - 1
                                      ? accent
                                      : accent.withValues(alpha: 0.35),
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(5)),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
