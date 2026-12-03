import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/domain/muscle_color.dart';
import '../../../shared/widgets/app_card.dart';
import '../../history/providers/history_providers.dart';

/// Reparto del volumen entre empuje, tirón, piernas y core: deja ver de
/// un vistazo si el entrenamiento está compensado.
class MuscleDonutCard extends ConsumerWidget {
  const MuscleDonutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final volumes = ref.watch(volumeByMuscleProvider).valueOrNull ?? const {};
    final days = ref.watch(muscleVolumeWindowProvider);
    final text = Theme.of(context).textTheme;

    final byRegion = <MuscleRegion, double>{};
    for (final e in volumes.entries) {
      final r = e.key.region;
      if (r == MuscleRegion.other) continue;
      byRegion[r] = (byRegion[r] ?? 0) + e.value;
    }
    final total = byRegion.values.fold(0.0, (a, b) => a + b);
    final ordered = MuscleRegion.values
        .where((r) => r != MuscleRegion.other)
        .toList(growable: false);
    int pct(MuscleRegion r) =>
        total == 0 ? 0 : ((byRegion[r] ?? 0) / total * 100).round();

    String? insight;
    if (total > 0) {
      final low = ordered.where((r) => r != MuscleRegion.core && pct(r) < 18);
      if (low.isNotEmpty) {
        insight = '${low.first.label} recibe poco volumen comparado con el resto.';
      } else {
        insight = 'Reparto compensado entre empuje, tirón y piernas.';
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardHeader(
              icon: Icons.donut_large_rounded,
              title: 'Equilibrio',
              color: Theme.of(context).colorScheme.primary,
              trailing: 'Últimos $days días',
            ),
            const SizedBox(height: 14),
            if (total == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text('Sin entrenamientos en este periodo',
                      style: text.bodySmall),
                ),
              )
            else
              Row(
                children: [
                  SizedBox.square(
                    dimension: 132,
                    child: PieChart(
                      PieChartData(
                        startDegreeOffset: -90,
                        sectionsSpace: 3,
                        centerSpaceRadius: 44,
                        sections: [
                          for (final r in ordered)
                            if ((byRegion[r] ?? 0) > 0)
                              PieChartSectionData(
                                value: byRegion[r],
                                color: r.color,
                                radius: 18,
                                showTitle: false,
                              ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      children: [
                        for (final r in ordered)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: r.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(r.label, style: text.bodyMedium),
                                ),
                                Text(
                                  '${pct(r)} %',
                                  style: text.titleSmall?.tabular,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            if (insight != null) ...[
              const SizedBox(height: 12),
              Text(insight, style: text.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
