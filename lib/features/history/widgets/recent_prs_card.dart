import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/app_theme.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/providers/settings_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/weight_format.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/widgets/app_card.dart';
import '../data/history_models.dart';
import '../providers/history_providers.dart';

/// Récords recientes en carrusel horizontal. El dorado se reserva para
/// los récords en toda la app.
class RecentPRsCard extends ConsumerWidget {
  const RecentPRsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(recentPRsProvider).valueOrNull ?? const <PrEvent>[];
    if (events.isEmpty) return const SizedBox.shrink();
    final now = ref.watch(clockProvider)();
    final unit = ref.watch(settingsProvider).weightUnit;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Récords recientes'),
        SizedBox(
          height: 124,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
            itemCount: events.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final e = events[i];
              return SizedBox(
                width: 172,
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  onTap: () =>
                      context.push(AppRoutes.historyExercise(e.exercise.id)),
                  semanticLabel: 'Récord en ${e.exercise.name}',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.emoji_events_rounded,
                              size: 15, color: AppColors.record),
                          const SizedBox(width: 5),
                          Text(
                            e.isWeightPR ? 'Peso máximo' : '1RM estimado',
                            style: text.labelSmall?.copyWith(
                              color: AppColors.record,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        e.exercise.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                      Text(
                        '${formatWeight(e.weightKg, unit)} × ${e.reps}',
                        style: text.headlineSmall,
                      ),
                      Text(relativeDay(e.when, now), style: text.labelMedium),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
