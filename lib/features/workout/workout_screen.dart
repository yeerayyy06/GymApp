import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/providers/clock_provider.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/week_strip.dart';
import '../history/data/history_models.dart';
import '../history/providers/history_providers.dart';
import '../routines/data/routine_models.dart';
import '../routines/providers/routine_providers.dart';
import 'active_session_view.dart';
import 'providers/rest_timer_provider.dart';
import 'providers/workout_providers.dart';

class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapProvider);
    return bootstrap.when(
      loading: () => const _WorkoutSkeleton(),
      error: (error, _) => LargeTitlePage(
        title: 'Entrenar',
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.page),
              child: Text('No se pudo abrir la base de datos.\n$error'),
            ),
          ),
        ],
      ),
      data: (_) {
        final session = ref.watch(activeSessionProvider);
        return session.when(
          loading: () => const _WorkoutSkeleton(),
          error: (error, _) => const _WorkoutSkeleton(),
          data: (s) => s == null
              ? const _WorkoutHome()
              : ActiveSessionView(session: s),
        );
      },
    );
  }
}

class _WorkoutSkeleton extends StatelessWidget {
  const _WorkoutSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LargeTitlePage(
      title: 'Entrenar',
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                SizedBox(height: 8),
                SkeletonCard(height: 150),
                SizedBox(height: 16),
                SkeletonCard(height: 50),
                SizedBox(height: 28),
                SkeletonCard(height: 130),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WorkoutHome extends ConsumerWidget {
  const _WorkoutHome();

  Future<void> _startEmpty(WidgetRef ref) async {
    ref.read(restTimerProvider.notifier).skip();
    await ref.read(workoutRepositoryProvider).startSession();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final routinesAsync = ref.watch(routinesProvider);

    return LargeTitlePage(
      eyebrow: longDate(now),
      title: 'Entrenar',
      actions: [
        GlassIconButton(
          icon: Icons.format_list_bulleted_rounded,
          label: 'Rutinas',
          onPressed: () => context.push('/workout/routines'),
        ),
      ],
      slivers: [
        const SliverToBoxAdapter(child: _ThisWeekCard()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.page, 16, AppSpace.page, 0),
            child: FilledButton.icon(
              onPressed: () => _startEmpty(ref),
              icon: const Icon(Icons.add_rounded, size: 22),
              label: const Text('Empezar entrenamiento'),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SectionTitle(
            'Rutinas',
            actionLabel: 'Ver todas',
            onAction: () => context.push('/workout/routines'),
          ),
        ),
        routinesAsync.when(
          loading: () => const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
              child: SkeletonCard(height: 130),
            ),
          ),
          error: (e, _) => SliverToBoxAdapter(child: Text('Error: $e')),
          data: (routines) {
            if (routines.isEmpty) {
              return const SliverToBoxAdapter(child: _NoRoutines());
            }
            return SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
              sliver: SliverList.separated(
                itemCount: routines.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) =>
                    _RoutineCard(routine: routines[i]),
              ),
            );
          },
        ),
        const SliverToBoxAdapter(child: _NearRecords()),
      ],
    );
  }
}

class _ThisWeekCard extends ConsumerWidget {
  const _ThisWeekCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final unit = ref.watch(settingsProvider).weightUnit;
    final monday = mondayOf(now);
    final summaries =
        ref.watch(sessionSummariesProvider).valueOrNull ?? const <SessionSummary>[];
    final week = summaries
        .where((s) => !s.session.startedAt.isBefore(monday))
        .toList(growable: false);
    final days = {for (final s in week) s.session.startedAt.weekday};
    final time = week.fold(Duration.zero, (a, s) => a + s.duration);
    final volume = week.fold(0.0, (a, s) => a + s.totalVolumeKg);
    final sets = week.fold(0, (a, s) => a + s.totalSets);
    final accent = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardHeader(
              icon: Icons.calendar_today_rounded,
              title: 'Esta semana',
              color: accent,
              trailing: week.isEmpty
                  ? 'Sin entrenos'
                  : '${week.length} ${week.length == 1 ? 'entreno' : 'entrenos'}',
            ),
            const SizedBox(height: 16),
            WeekStrip(trainedWeekdays: days, todayWeekday: now.weekday),
            const SizedBox(height: 18),
            StatRow(
              dense: true,
              stats: [
                StatItem('Tiempo', week.isEmpty ? '—' : durationLabel(time)),
                StatItem(
                  'Volumen',
                  week.isEmpty ? '—' : formatVolumeInUnit(volume, unit),
                ),
                StatItem('Series', week.isEmpty ? '—' : '$sets'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RoutineCard extends ConsumerWidget {
  const _RoutineCard({required this.routine});

  final RoutineWithExercises routine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final names = routine.exercises.map((e) => e.exercise.name).join(' · ');
    return AppCard(
      onTap: () =>
          context.push('/workout/routines/${routine.routine.id}/edit'),
      semanticLabel: 'Editar ${routine.routine.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(routine.routine.name, style: text.titleMedium),
              ),
              Text(
                '${routine.exerciseCount} ejercicios · ${routine.totalTargetSets} series',
                style: text.labelMedium,
              ),
            ],
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              names,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall,
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              ref.read(restTimerProvider.notifier).skip();
              await ref.read(workoutRepositoryProvider).startSessionFromRoutine(
                    routine.routine.id,
                    incrementKgFor: ref.read(incrementResolverProvider),
                  );
            },
            child: const Text('Empezar rutina'),
          ),
        ],
      ),
    );
  }
}

class _NoRoutines extends StatelessWidget {
  const _NoRoutines();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        child: Column(
          children: [
            Icon(Icons.format_list_bulleted_rounded,
                size: 30, color: AppColors.label2),
            const SizedBox(height: 10),
            Text('Crea tu primera rutina', style: text.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Guarda ejercicios y series para empezar en un toque.',
              textAlign: TextAlign.center,
              style: text.bodySmall,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: () => context.push('/workout/routines/new'),
                    child: const Text('Crear rutina'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonal(
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: () => context.push('/workout/routines'),
                    child: const Text('Plantillas'),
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

/// Ejercicios en los que el último peso está cerca del récord.
class _NearRecords extends ConsumerWidget {
  const _NearRecords();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(nearPRsProvider).valueOrNull ?? const <NearPR>[];
    if (list.isEmpty) return const SizedBox.shrink();
    final unit = ref.watch(settingsProvider).weightUnit;
    final text = Theme.of(context).textTheme;
    final items = list.take(3).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Cerca de tu récord'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(items[i].exercise.name,
                                  style: text.titleSmall),
                            ),
                            Text(
                              'faltan ${formatWeight(items[i].gapKg, unit)}',
                              style: text.labelMedium?.tabular.copyWith(
                                color: AppColors.record,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: items[i].progressRatio,
                            minHeight: 5,
                            color: AppColors.record,
                            backgroundColor: AppColors.fill3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Último ${formatWeight(items[i].lastKg, unit)} × ${items[i].lastReps} · récord ${formatWeight(items[i].bestKg, unit)}',
                          style: text.labelMedium?.tabular,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
