import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/providers/clock_provider.dart';
import '../../core/services/health_service.dart';
import '../../shared/date_labels.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/line_chart_card.dart';
import 'providers/health_providers.dart';
import 'widgets/activity_rings.dart';
import 'widgets/sleep_sheet.dart';

String _sleepLabel(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

class HealthScreen extends ConsumerWidget {
  const HealthScreen({super.key, this.showBack = false});

  /// Se abre desde Tú, con botón de volver.
  final bool showBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);
    final now = ref.watch(clockProvider)();

    return LargeTitlePage(
      eyebrow: capitalize(longDate(now)),
      title: 'Salud',
      showBack: showBack,
      slivers: [
        SliverToBoxAdapter(child: _RingsSummary(health: health, now: now)),
        SliverToBoxAdapter(child: _SleepCard(health: health, now: now)),
        SliverToBoxAdapter(child: _WaterCard(health: health, now: now)),
        SliverToBoxAdapter(
          child: LineChartCard(
            title: 'Tendencia de sueño',
            icon: Icons.bedtime_rounded,
            color: AppColors.sleep,
            points: _sleepPoints(health),
            unit: ' h',
            daysWindow: 30,
            emptyMessage: 'Registra al menos dos noches para ver la tendencia.',
          ),
        ),
      ],
    );
  }

  static List<ChartPoint> _sleepPoints(HealthData health) {
    final points = <ChartPoint>[];
    health.sleepByDate.forEach((key, entry) {
      final p = key.split('-');
      if (p.length != 3) return;
      points.add(ChartPoint(
        time: DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])),
        value: entry.hours,
      ));
    });
    return points;
  }
}

class _RingsSummary extends ConsumerWidget {
  const _RingsSummary({required this.health, required this.now});

  final HealthData health;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sleep = health.sleepFor(now);
    final water = health.waterFor(now);
    final sets = ref.watch(todaySetsProvider);
    final text = Theme.of(context).textTheme;

    final metrics = [
      (
        label: 'Sueño',
        color: AppColors.sleep,
        value: sleep == null ? '—' : _sleepLabel(sleep.minutes),
        goal: 'de ${_sleepLabel(health.sleepGoalMinutes)}',
        progress: sleep == null ? 0.0 : sleep.minutes / health.sleepGoalMinutes,
        icon: Icons.bedtime_rounded,
      ),
      (
        label: 'Entreno',
        color: AppColors.training,
        value: '$sets',
        goal: 'de $dailySetsGoal series',
        progress: sets / dailySetsGoal,
        icon: Icons.fitness_center_rounded,
      ),
      (
        label: 'Agua',
        color: AppColors.water,
        value: '$water',
        goal: 'de ${health.waterGoalGlasses} vasos',
        progress: health.waterGoalGlasses == 0
            ? 0.0
            : water / health.waterGoalGlasses,
        icon: Icons.water_drop_rounded,
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        child: Row(
          children: [
            ActivityRings(
              size: 150,
              rings: [
                for (final m in metrics)
                  RingData(
                    progress: m.progress,
                    color: m.color,
                    trackColor: m.color.withValues(alpha: 0.2),
                    icon: m.icon,
                  ),
              ],
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < metrics.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    Text(metrics[i].label,
                        style: text.titleSmall?.copyWith(color: metrics[i].color)),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: metrics[i].value,
                            style: text.headlineSmall?.copyWith(height: 1.15),
                          ),
                          TextSpan(
                            text: '  ${metrics[i].goal}',
                            style: text.labelMedium,
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SleepCard extends ConsumerWidget {
  const _SleepCard({required this.health, required this.now});

  final HealthData health;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final today = health.sleepFor(now);
    final days = [
      for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i),
    ];
    final maxMin = [
      health.sleepGoalMinutes,
      for (final d in days) health.sleepFor(d)?.minutes ?? 0,
    ].reduce((a, b) => a > b ? a : b);

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        onTap: () => SleepSheet.show(context, ref, now),
        semanticLabel: 'Registrar sueño',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardHeader(
              icon: Icons.bedtime_rounded,
              title: 'Sueño',
              color: AppColors.sleep,
              trailing: 'Anoche',
              showChevron: true,
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (today == null)
                        Text('Sin registrar', style: text.headlineSmall)
                      else
                        MetricText(
                          value: '${today.minutes ~/ 60}',
                          unit: 'h ${today.minutes % 60} min',
                        ),
                      const SizedBox(height: 4),
                      if (today == null)
                        Text('Toca para añadir cuánto dormiste',
                            style: text.labelMedium)
                      else
                        Row(
                          children: [
                            for (var q = 1; q <= 5; q++)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: q <= today.quality
                                        ? AppColors.sleep
                                        : AppColors.fill3,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 4),
                            Text('Calidad ${today.quality}/5',
                                style: text.labelMedium),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  height: 64,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final d in days)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                width: 10,
                                height: 4 +
                                    40 *
                                        ((health.sleepFor(d)?.minutes ?? 0) /
                                            (maxMin == 0 ? 1 : maxMin)),
                                decoration: BoxDecoration(
                                  color: health.sleepFor(d) == null
                                      ? AppColors.fill3
                                      : AppColors.sleep.withValues(
                                          alpha: d.day == now.day ? 1 : 0.55),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                weekdayInitials[d.weekday - 1],
                                style: text.labelSmall?.copyWith(
                                  fontSize: 10,
                                  color: AppColors.label3,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WaterCard extends ConsumerWidget {
  const _WaterCard({required this.health, required this.now});

  final HealthData health;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glasses = health.waterFor(now);
    final goal = health.waterGoalGlasses;
    final notifier = ref.read(healthProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardHeader(
              icon: Icons.water_drop_rounded,
              title: 'Agua',
              color: AppColors.water,
              trailing: 'Hoy',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MetricText(value: '$glasses', unit: 'de $goal vasos'),
                ),
                _RoundButton(
                  icon: Icons.remove_rounded,
                  label: 'Quitar vaso',
                  onTap: glasses > 0
                      ? () => notifier.setWater(now, glasses - 1)
                      : null,
                ),
                const SizedBox(width: 10),
                _RoundButton(
                  icon: Icons.add_rounded,
                  label: 'Añadir vaso',
                  filled: true,
                  onTap: () => notifier.setWater(now, glasses + 1),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < goal; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => notifier.setWater(now, i + 1 == glasses ? i : i + 1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        height: 26,
                        decoration: BoxDecoration(
                          color: i < glasses ? AppColors.water : AppColors.fill4,
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled
                ? AppColors.water.withValues(alpha: onTap == null ? 0.3 : 1)
                : AppColors.fill3,
          ),
          child: Icon(
            icon,
            size: 22,
            color: filled
                ? Colors.black
                : (onTap == null ? AppColors.label3 : AppColors.label),
          ),
        ),
      ),
    );
  }
}
