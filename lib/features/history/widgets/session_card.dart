import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/app_theme.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/providers/settings_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/weight_format.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/session_title.dart';
import '../../../shared/widgets/app_card.dart';
import '../data/history_models.dart';

/// Tarjeta de entrenamiento (estilo Hevy): título, cuándo, métricas
/// y los primeros ejercicios.
class SessionCard extends ConsumerWidget {
  const SessionCard({super.key, required this.summary});

  final SessionSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final unit = ref.watch(settingsProvider).weightUnit;
    final now = ref.watch(clockProvider)();
    final session = summary.session;
    final title = watchSessionTitle(ref, session);
    final lines = summary.exerciseSummaries
        .where((l) => l.setCount > 0)
        .toList(growable: false);
    final shown = lines.take(3).toList(growable: false);

    return AppCard(
      onTap: () => context.push(AppRoutes.historySession(session.id)),
      semanticLabel: '$title, ${relativeDay(session.startedAt, now)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: text.titleMedium)),
              const Icon(Icons.chevron_right_rounded,
                  size: 22, color: AppColors.label3),
            ],
          ),
          const SizedBox(height: 1),
          Text(
            '${relativeDay(session.startedAt, now)} · ${clock(session.startedAt)}',
            style: text.labelMedium,
          ),
          const SizedBox(height: 14),
          StatRow(
            dense: true,
            stats: [
              StatItem('Tiempo', durationLabel(summary.duration)),
              StatItem('Volumen', formatVolumeInUnit(summary.totalVolumeKg, unit)),
              StatItem('Series', '${summary.totalSets}'),
            ],
          ),
          if (shown.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 10),
            for (final l in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: Text(
                        '${l.setCount} ×',
                        style: text.bodyMedium?.tabular
                            .copyWith(color: AppColors.label2),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        l.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            if (lines.length > shown.length)
              Text(
                '+${lines.length - shown.length} '
                '${lines.length - shown.length == 1 ? 'ejercicio' : 'ejercicios'}',
                style: text.labelMedium,
              ),
          ],
        ],
      ),
    );
  }
}
