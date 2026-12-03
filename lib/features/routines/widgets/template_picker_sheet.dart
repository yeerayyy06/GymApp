import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../workout/providers/workout_providers.dart';
import '../data/routine_models.dart';
import '../data/routine_templates.dart';
import '../providers/routine_providers.dart';

class TemplatePickerSheet extends ConsumerWidget {
  const TemplatePickerSheet({super.key});

  static Future<bool> show(BuildContext context) async {
    final height = MediaQuery.of(context).size.height * 0.86;
    final result = await showGlassSheet<bool>(
      context: context,
      builder: (_) => SizedBox(height: height, child: const TemplatePickerSheet()),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text('Plantillas', style: text.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            'Rutinas probadas para empezar. Podrás editarlas después.',
            style: text.bodySmall,
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            itemCount: routineTemplates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final t = routineTemplates[i];
              return _TemplateCard(
                template: t,
                onInstall: () async {
                  final created = await _install(ref, t, context);
                  if (!context.mounted) return;
                  if (created != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Rutina "${t.name}" añadida')),
                    );
                    Navigator.of(context).pop(true);
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<String?> _install(
    WidgetRef ref,
    RoutineTemplate t,
    BuildContext context,
  ) async {
    final exercises =
        ref.read(exercisesProvider).valueOrNull ?? const [];
    final byName = <String, String>{
      for (final e in exercises) e.name.toLowerCase(): e.id,
    };
    final drafts = <RoutineExerciseDraft>[];
    for (final templateEx in t.exercises) {
      final id = byName[templateEx.exerciseName.toLowerCase()];
      if (id == null) continue;
      drafts.add(RoutineExerciseDraft(
        exerciseId: id,
        exerciseName: templateEx.exerciseName,
        targetSets: templateEx.targetSets,
        targetRepsMin: templateEx.targetRepsMin,
        targetRepsMax: templateEx.targetRepsMax,
      ));
    }
    if (drafts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se han encontrado los ejercicios necesarios',
          ),
        ),
      );
      return null;
    }
    return ref.read(routineRepositoryProvider).createRoutine(
          name: t.name,
          description: t.description,
          exercises: drafts,
        );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({required this.template, required this.onInstall});

  final RoutineTemplate template;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sets = template.exercises.fold<int>(0, (a, e) => a + e.targetSets);
    return AppCard(
      color: AppColors.surface2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(template.name, style: text.titleMedium),
                    Text(template.description, style: text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.tonal(
                onPressed: onInstall,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                child: const Text('Añadir'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            template.exercises.map((e) => e.exerciseName).join(' · '),
            style: text.bodySmall?.copyWith(color: AppColors.label),
          ),
          const SizedBox(height: 6),
          Text(
            '${template.exercises.length} ejercicios · $sets series',
            style: text.labelMedium,
          ),
        ],
      ),
    );
  }
}
