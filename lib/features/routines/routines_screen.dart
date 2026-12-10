import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../shared/widgets/action_sheet.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/skeleton.dart';
import '../workout/providers/rest_timer_provider.dart';
import '../workout/providers/workout_providers.dart';
import 'data/routine_models.dart';
import 'providers/routine_providers.dart';
import 'widgets/template_picker_sheet.dart';

class RoutinesScreen extends ConsumerWidget {
  const RoutinesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routinesAsync = ref.watch(routinesProvider);
    return LargeTitlePage(
      showBack: true,
      title: 'Rutinas',
      actions: [
        GlassIconButton(
          icon: Icons.auto_awesome_motion_rounded,
          label: 'Plantillas',
          onPressed: () => TemplatePickerSheet.show(context),
        ),
        GlassIconButton(
          icon: Icons.add_rounded,
          iconSize: 24,
          label: 'Nueva rutina',
          onPressed: () => context.push('/workout/routines/new'),
        ),
      ],
      slivers: routinesAsync.when(
        loading: () => const [
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
            sliver: SliverToBoxAdapter(child: SkeletonCard(height: 120)),
          ),
        ],
        error: (e, _) => [SliverToBoxAdapter(child: Text('Error: $e'))],
        data: (routines) {
          if (routines.isEmpty) {
            return [
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Empty(
                  onTemplate: () => TemplatePickerSheet.show(context),
                  onCreate: () => context.push('/workout/routines/new'),
                ),
              ),
            ];
          }
          return [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
              sliver: SliverList.separated(
                itemCount: routines.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _RoutineTile(routine: routines[i]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.page, 16, AppSpace.page, 0),
                child: FilledButton.tonalIcon(
                  onPressed: () => TemplatePickerSheet.show(context),
                  icon: const Icon(Icons.auto_awesome_motion_rounded, size: 20),
                  label: const Text('Añadir desde plantilla'),
                ),
              ),
            ),
          ];
        },
      ),
    );
  }
}

class _RoutineTile extends ConsumerWidget {
  const _RoutineTile({required this.routine});

  final RoutineWithExercises routine;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Eliminar rutina',
      message: 'Se eliminará "${routine.routine.name}". Tus entrenamientos pasados se conservan.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(routineRepositoryProvider).deleteRoutine(routine.routine.id);
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    ref.read(restTimerProvider.notifier).skip();
    await ref.read(workoutRepositoryProvider).startSessionFromRoutine(
          routine.routine.id,
          incrementKgFor: ref.read(incrementResolverProvider),
        );
    if (context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final names = routine.exercises.map((e) => e.exercise.name).join(' · ');
    return AppCard(
      onTap: () => context.push('/workout/routines/${routine.routine.id}/edit'),
      onLongPress: () => _menu(context, ref),
      semanticLabel: 'Editar ${routine.routine.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(routine.routine.name, style: text.titleMedium)),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _menu(context, ref),
                child: Padding(
                  padding: EdgeInsets.only(left: 12),
                  child: Icon(Icons.more_horiz_rounded, color: AppColors.label2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${routine.exerciseCount} ejercicios · ${routine.totalTargetSets} series',
            style: text.labelMedium,
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(names, maxLines: 3, overflow: TextOverflow.ellipsis, style: text.bodySmall),
          ],
        ],
      ),
    );
  }

  void _menu(BuildContext context, WidgetRef ref) {
    showActionSheet(
      context,
      title: routine.routine.name,
      actions: [
        SheetAction(
          label: 'Empezar rutina',
          icon: Icons.play_arrow_rounded,
          onSelected: () => _start(context, ref),
        ),
        SheetAction(
          label: 'Editar',
          icon: Icons.edit_rounded,
          onSelected: () =>
              context.push('/workout/routines/${routine.routine.id}/edit'),
        ),
        SheetAction(
          label: 'Eliminar rutina',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onSelected: () => _delete(context, ref),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onTemplate, required this.onCreate});

  final VoidCallback onTemplate;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 0, 40, 100),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.format_list_bulleted_rounded,
              size: 44, color: AppColors.label3),
          const SizedBox(height: 14),
          Text('Sin rutinas', style: text.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Guarda tus ejercicios habituales o parte de una plantilla probada.',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: onTemplate, child: const Text('Ver plantillas')),
          const SizedBox(height: 8),
          TextButton(onPressed: onCreate, child: const Text('Crear desde cero')),
        ],
      ),
    );
  }
}
