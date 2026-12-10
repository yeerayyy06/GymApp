import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/database/app_database.dart';
import '../../core/domain/muscle_group.dart';
import '../../core/providers/clock_provider.dart';
import '../../core/providers/exercise_notes_provider.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/services/settings_service.dart';
import '../../core/utils/one_rep_max.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/line_chart_card.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/skeleton.dart';
import '../exercises/widgets/exercise_note_sheet.dart';
import '../exercises/widgets/exercise_video_sheet.dart';
import 'data/history_models.dart';
import 'providers/history_providers.dart';
import 'widgets/pr_kinds.dart';

class ExerciseHistoryScreen extends ConsumerWidget {
  const ExerciseHistoryScreen({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(exerciseHistoryProvider(exerciseId));
    final history = async.valueOrNull;
    final exercise = history?.exercise;
    final muscles =
        exercise?.primaryMuscles.map((m) => m.displayName).join(' · ');

    return LargeTitlePage(
      showBack: true,
      title: exercise?.name ?? 'Ejercicio',
      eyebrow: [
        if (muscles != null && muscles.isNotEmpty) muscles,
        if (exercise?.equipment != null) exercise!.equipment!,
      ].join(' · '),
      actions: [
        if (exercise != null)
          GlassIconButton(
            icon: Icons.play_arrow_rounded,
            label: 'Ver técnica',
            onPressed: () => ExerciseVideoSheet.show(context, exercise.name),
          ),
      ],
      slivers: async.when(
        loading: () => const [
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  SizedBox(height: 8),
                  SkeletonCard(height: 110),
                  SizedBox(height: 10),
                  SkeletonCard(height: 230),
                ],
              ),
            ),
          ),
        ],
        error: (e, _) => [SliverToBoxAdapter(child: Text('Error: $e'))],
        data: (h) => h == null
            ? const [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Este ejercicio ya no existe.'),
                  ),
                ),
              ]
            : _content(context, ref, h),
      ),
    );
  }

  List<Widget> _content(BuildContext context, WidgetRef ref, ExerciseHistory h) {
    final unit = ref.watch(settingsProvider).weightUnit;
    final text = Theme.of(context).textTheme;
    final prs = h.prs;
    final points = <ChartPoint>[];
    for (final e in h.entries) {
      final working = e.sets.where((s) => !s.isWarmup);
      if (working.isEmpty) continue;
      final best = working
          .map((s) => estimatedOneRepMax(weightKg: s.weightKg, reps: s.reps))
          .reduce((a, b) => a > b ? a : b);
      points.add(ChartPoint(time: e.session.startedAt, value: unit.fromKg(best)));
    }

    final note = ref.watch(exerciseNotesProvider.select((m) => m[h.exercise.id]));

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
          child: AppCard(
            onTap: () => showExerciseNoteSheet(context, exercise: h.exercise),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    note == null ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                    size: 18,
                    color: note == null ? AppColors.label3 : AppColors.orange,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Nota fija', style: text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        note ?? 'Ajustes de la máquina, agarre, técnica… Se ve cada vez que lo haces.',
                        style: text.bodyMedium?.copyWith(
                          color: note == null ? AppColors.label3 : AppColors.label,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.label3),
              ],
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardHeader(
                  icon: Icons.emoji_events_rounded,
                  title: 'Récords',
                  color: AppColors.record,
                  trailing: '${h.totalSets} series en total',
                ),
                const SizedBox(height: 12),
                if (prs == null)
                  Text('Completa una serie para ver tus récords.',
                      style: text.bodySmall)
                else
                  StatRow(
                    stats: [
                      StatItem('Peso máx.', formatWeight(prs.bestWeightKg, unit)),
                      StatItem('1RM est.', formatWeight(prs.bestEst1RMKg, unit)),
                      StatItem('Mejor serie',
                          formatVolumeInUnit(prs.bestVolumeSetKg, unit)),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: LineChartCard(
          title: '1RM estimado',
          icon: Icons.show_chart_rounded,
          points: points,
          unit: ' ${unit.label}',
          daysWindow: 180,
          emptyMessage: 'Entrena este ejercicio en dos sesiones para ver tu progreso.',
        ),
      ),
      if (h.entries.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SectionTitle('Sesiones')),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
          sliver: SliverList.separated(
            itemCount: h.entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) =>
                _EntryCard(entry: h.entries[i], unit: unit),
          ),
        ),
      ],
    ];
  }
}

class _EntryCard extends ConsumerWidget {
  const _EntryCard({required this.entry, required this.unit});

  final ExerciseSessionEntry entry;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final now = ref.watch(clockProvider)();
    final prs = ref.watch(prLabelsProvider);
    var working = 0;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      onTap: () => context.push(AppRoutes.historySession(entry.session.id)),
      semanticLabel: 'Ver entrenamiento',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${relativeDay(entry.session.startedAt, now)} · ${clock(entry.session.startedAt)}',
                  style: text.titleSmall,
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 20, color: AppColors.label3),
            ],
          ),
          const SizedBox(height: 6),
          for (final LoggedSetRow s in entry.sets)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      s.isWarmup ? 'C' : '${++working}',
                      style: text.bodyMedium?.tabular.copyWith(
                        color: s.isWarmup ? AppColors.orange : AppColors.label2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${formatWeight(s.weightKg, unit)} × ${s.reps}',
                      style: text.bodyLarge?.tabular,
                    ),
                  ),
                  if ((prs[s.id] ?? const {}).isNotEmpty)
                    const Tag('Récord',
                        color: AppColors.record, icon: Icons.emoji_events_rounded)
                  else if (!s.isWarmup)
                    Text(
                      formatWeight(
                          estimatedOneRepMax(weightKg: s.weightKg, reps: s.reps),
                          unit),
                      style: text.labelMedium?.tabular,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
