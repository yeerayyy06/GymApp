import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/domain/muscle_color.dart';
import '../../../core/domain/muscle_group.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../providers/workout_providers.dart';
import 'exercise_create_dialog.dart';

/// Selector de ejercicios: búsqueda, filtro por región y alta rápida.
class ExercisePickerSheet extends ConsumerStatefulWidget {
  const ExercisePickerSheet({super.key});

  static Future<ExerciseRow?> show(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.86;
    return showGlassSheet<ExerciseRow>(
      context: context,
      builder: (_) => SizedBox(height: height, child: const ExercisePickerSheet()),
    );
  }

  @override
  ConsumerState<ExercisePickerSheet> createState() =>
      _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends ConsumerState<ExercisePickerSheet> {
  String _query = '';
  MuscleRegion? _region;

  MuscleRegion _regionOf(ExerciseRow e) => e.primaryMuscles.isEmpty
      ? MuscleRegion.other
      : e.primaryMuscles.first.region;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final exercises = ref.watch(exercisesProvider).valueOrNull;
    final filtered = (exercises ?? const <ExerciseRow>[])
        .where((e) => _query.isEmpty || e.name.toLowerCase().contains(_query))
        .where((e) => _region == null || _regionOf(e) == _region)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
          child: Row(
            children: [
              Expanded(child: Text('Añadir ejercicio', style: text.titleLarge)),
              TextButton(
                onPressed: () async {
                  final created = await ExerciseCreateDialog.show(context);
                  if (!context.mounted || created == null) return;
                  Navigator.of(context).pop(created);
                },
                child: const Text('Crear'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: TextField(
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Buscar ejercicio',
              prefixIcon: Icon(Icons.search_rounded, color: AppColors.label2),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _Chip(
                label: 'Todos',
                selected: _region == null,
                onTap: () => setState(() => _region = null),
              ),
              for (final r in MuscleRegion.values.where((r) => r != MuscleRegion.other))
                _Chip(
                  label: r.label,
                  color: r.color,
                  selected: _region == r,
                  onTap: () => setState(() => _region = _region == r ? null : r),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: exercises == null
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? Center(
                      child: Text('No hay ejercicios que coincidan',
                          style: text.bodySmall),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final e = filtered[i];
                        final region = _regionOf(e);
                        final muscles =
                            e.primaryMuscles.map((m) => m.displayName).join(', ');
                        return Semantics(
                          button: true,
                          label: e.name,
                          excludeSemantics: true,
                          onTap: () => Navigator.of(context).pop(e),
                          child: InkWell(
                            onTap: () => Navigator.of(context).pop(e),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 10),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: region.color.withValues(alpha: 0.18),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      e.name.characters.first.toUpperCase(),
                                      style: text.titleSmall
                                          ?.copyWith(color: region.color),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(e.name, style: text.bodyLarge),
                                        Text(
                                          [
                                            if (muscles.isNotEmpty) muscles,
                                            if (e.equipment != null) e.equipment!,
                                          ].join(' · '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: text.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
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

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.label : AppColors.fill3,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (color != null) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: text.labelMedium?.copyWith(
                    color: selected ? AppColors.background : AppColors.label,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
