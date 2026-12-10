import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/database/app_database.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/session_title.dart';
import '../../shared/widgets/action_sheet.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/liquid_glass.dart';
import 'data/workout_repository.dart';
import 'providers/rest_timer_provider.dart';
import 'providers/workout_providers.dart';
import 'widgets/elapsed_timer.dart';
import 'widgets/exercise_picker_sheet.dart';
import 'widgets/logged_exercise_card.dart';
import 'widgets/save_as_routine_dialog.dart';

class ActiveSessionView extends ConsumerWidget {
  const ActiveSessionView({super.key, required this.session});

  final WorkoutSessionRow session;

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(workoutRepositoryProvider);
    final pending = await repo.countIncompleteSets(session.id);
    if (!context.mounted) return;
    final ok = await confirmAction(
      context,
      title: 'Terminar entrenamiento',
      message: pending == 0
          ? 'Se guardará en tu historial.'
          : pending == 1
              ? 'Hay 1 serie sin marcar: se descartará al terminar.'
              : 'Hay $pending series sin marcar: se descartarán al terminar.',
      confirmLabel: 'Terminar',
    );
    if (!ok) return;
    ref.read(restTimerProvider.notifier).skip();
    final result = await repo.endSession(session.id);
    if (!context.mounted) return;
    if (result == EndSessionResult.discardedEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No había series completadas: no se ha guardado.'),
        ),
      );
      return;
    }
    context.go(AppRoutes.historySession(session.id));
  }

  Future<void> _discard(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Descartar entrenamiento',
      message: 'Se borrará esta sesión y todas sus series.',
      confirmLabel: 'Descartar',
      destructive: true,
    );
    if (!ok) return;
    ref.read(restTimerProvider.notifier).skip();
    await ref.read(workoutRepositoryProvider).cancelSession(session.id);
  }

  Future<void> _addExercise(BuildContext context, WidgetRef ref) async {
    final picked = await ExercisePickerSheet.show(context);
    if (picked == null) return;
    await ref.read(workoutRepositoryProvider).addLoggedExercise(
          sessionId: session.id,
          exerciseId: picked.id,
          incrementKgFor: ref.read(incrementResolverProvider),
        );
  }

  void _more(BuildContext context, WidgetRef ref) {
    showActionSheet(
      context,
      actions: [
        SheetAction(
          label: 'Guardar como rutina',
          icon: Icons.bookmark_add_outlined,
          onSelected: () => SaveAsRoutineDialog.show(
            context,
            ref: ref,
            sessionId: session.id,
          ),
        ),
        SheetAction(
          label: 'Descartar entrenamiento',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onSelected: () => _discard(context, ref),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries =
        ref.watch(loggedExercisesProvider(session.id)).valueOrNull ?? const [];
    final stats = ref.watch(sessionLiveStatsProvider(session.id)).valueOrNull ??
        SessionLiveStats.empty;
    final unit = ref.watch(settingsProvider).weightUnit;
    final text = Theme.of(context).textTheme;

    return LargeTitlePage(
      eyebrow: 'En curso · desde ${clock(session.startedAt)}',
      title: watchSessionTitle(ref, session),
      actions: [
        GlassIconButton(
          icon: Icons.more_horiz_rounded,
          label: 'Más opciones',
          onPressed: () => _more(context, ref),
        ),
        GlassButton(
          label: 'Terminar',
          prominent: true,
          height: 40,
          onPressed: () => _finish(context, ref),
        ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding:
                const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
            child: AppCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Duración', style: text.labelMedium),
                        const SizedBox(height: 2),
                        ElapsedTimer(
                          startedAt: session.startedAt,
                          style: text.headlineSmall,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: StatRow(
                      stats: [
                        StatItem('Volumen', formatVolumeInUnit(stats.volumeKg, unit)),
                        StatItem(
                          'Series',
                          stats.totalSets == 0
                              ? '0'
                              : '${stats.completedSets}/${stats.totalSets}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (entries.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 40, 32, 24),
              child: Column(
                children: [
                  Icon(Icons.fitness_center_rounded,
                      size: 34, color: AppColors.label3),
                  const SizedBox(height: 12),
                  Text('Añade tu primer ejercicio', style: text.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Busca en el catálogo o crea uno propio.',
                    textAlign: TextAlign.center,
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (context, i) => LoggedExerciseCard(
              key: ValueKey(entries[i].logged.id),
              entry: entries[i],
              index: i,
              count: entries.length,
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding:
                const EdgeInsets.fromLTRB(AppSpace.page, 14, AppSpace.page, 0),
            child: FilledButton.tonalIcon(
              onPressed: () => _addExercise(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Añadir ejercicio'),
            ),
          ),
        ),
      ],
    );
  }
}
