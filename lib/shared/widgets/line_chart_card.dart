import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../date_labels.dart';
import 'app_card.dart';

class ChartPoint {
  const ChartPoint({required this.time, required this.value});
  final DateTime time;
  final double value;
}

/// Gráfico de evolución al estilo de Salud: valor actual grande con su
/// variación en el periodo y una línea limpia con ejes discretos.
class LineChartCard extends StatelessWidget {
  const LineChartCard({
    super.key,
    required this.title,
    required this.icon,
    required this.points,
    this.unit = '',
    this.emptyMessage = 'Aún no hay datos suficientes',
    this.height = 150,
    this.daysWindow = 30,
    this.valueFormatter,
    this.color,
    this.padding = const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
    this.lowerIsBetter = false,
  });

  final String title;
  final IconData icon;
  final List<ChartPoint> points;
  final String unit;
  final String emptyMessage;
  final double height;
  final int daysWindow;
  final String Function(double value)? valueFormatter;
  final Color? color;
  final EdgeInsetsGeometry padding;

  /// Para métricas donde bajar es bueno (no cambia colores, solo el
  /// signo con el que se lee la variación).
  final bool lowerIsBetter;

  String _fmt(double v) => valueFormatter?.call(v) ?? decimal(v);

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final cutoff = DateTime(now.year, now.month, now.day - daysWindow);
    final data = points.where((p) => p.time.isAfter(cutoff)).toList()
      ..sort((a, b) => a.time.compareTo(b.time));

    final window = daysWindow >= 360
        ? '${(daysWindow / 365).round()} año'
        : daysWindow >= 60
            ? '${(daysWindow / 30).round()} meses'
            : '$daysWindow días';

    Widget? headline;
    if (data.isNotEmpty) {
      final last = data.last;
      final delta = data.length > 1 ? last.value - data.first.value : null;
      headline = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MetricText(value: _fmt(last.value), unit: unit.trim()),
          Text(
            delta == null || delta.abs() < 0.05
                ? 'Último registro · ${shortDate(last.time)}'
                : '${delta > 0 ? '+' : '−'}${_fmt(delta.abs())}${unit.trim().isEmpty ? '' : ' ${unit.trim()}'} en $window',
            style: text.labelMedium,
          ),
        ],
      );
    }

    return Padding(
      padding: padding,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardHeader(icon: icon, title: title, color: c, trailing: window),
            if (headline != null) ...[
              const SizedBox(height: 10),
              headline,
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: height,
              child: data.length < 2
                  ? Center(
                      child: Text(
                        emptyMessage,
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                    )
                  : _chart(context, data, c),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chart(BuildContext context, List<ChartPoint> data, Color c) {
    final text = Theme.of(context).textTheme;
    final values = data.map((p) => p.value).toList();
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final pad = math.max((maxVal - minVal) * 0.2, 0.5);
    final minY = minVal - pad;
    final maxY = maxVal + pad;
    final minX = data.first.time.millisecondsSinceEpoch.toDouble();
    final maxX = data.last.time.millisecondsSinceEpoch.toDouble();
    final span = math.max(maxX - minX, 1.0);
    final axis = text.labelSmall?.tabular.copyWith(color: AppColors.label3);

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: (maxY - minY) / 3,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: AppColors.separator,
            strokeWidth: 0.6,
            dashArray: [3, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: (maxY - minY) / 3,
              getTitlesWidget: (value, meta) {
                if (value == meta.min || value == meta.max) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(_fmt(value), style: axis),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: span / 2,
              getTitlesWidget: (value, meta) {
                // Solo inicio, mitad y final: evita etiquetas solapadas.
                final mid = minX + span / 2;
                final keep = value == meta.min ||
                    value == meta.max ||
                    (value - mid).abs() < span * 0.02;
                if (!keep) return const SizedBox.shrink();
                final d = DateTime.fromMillisecondsSinceEpoch(value.toInt());
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(shortDate(d), style: axis),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.surface3,
            tooltipRoundedRadius: 10,
            getTooltipItems: (touched) => touched.map((t) {
              final d = DateTime.fromMillisecondsSinceEpoch(t.x.toInt());
              return LineTooltipItem(
                '${_fmt(t.y)}$unit\n',
                const TextStyle(
                  color: AppColors.label,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                children: [
                  TextSpan(
                    text: shortDate(d),
                    style: const TextStyle(
                      color: AppColors.label2,
                      fontWeight: FontWeight.w400,
                      fontSize: 12,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (final p in data)
                FlSpot(p.time.millisecondsSinceEpoch.toDouble(), p.value),
            ],
            color: c,
            barWidth: 2.2,
            isCurved: true,
            curveSmoothness: 0.18,
            preventCurveOverShooting: true,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              checkToShowDot: (spot, bar) =>
                  bar.spots.length <= 24 || spot == bar.spots.last,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: index == bar.spots.length - 1 ? 4 : 2.4,
                color: c,
                strokeColor: AppColors.surface1,
                strokeWidth: index == bar.spots.length - 1 ? 2 : 0,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [c.withValues(alpha: 0.18), c.withValues(alpha: 0)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
