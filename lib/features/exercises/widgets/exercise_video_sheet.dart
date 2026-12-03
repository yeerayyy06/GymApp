import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../data/exercise_videos.dart';

/// Técnica del ejercicio: abre una búsqueda en YouTube (en iPhone, en la
/// app de YouTube si está instalada) con tutoriales actualizados.
class ExerciseVideoSheet {
  static Future<void> show(BuildContext context, String exerciseName) {
    return showGlassSheet<void>(
      context: context,
      builder: (_) => _Sheet(exerciseName: exerciseName),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.exerciseName});

  final String exerciseName;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.play_arrow_rounded,
                  size: 34, color: AppColors.red),
            ),
            const SizedBox(height: 16),
            Text(exerciseName, style: text.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Abre tutoriales de técnica en YouTube. Al volver, tu '
              'entrenamiento sigue aquí.',
              style: text.bodyMedium?.copyWith(color: AppColors.label2),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                openExerciseVideo(exerciseName);
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 20),
              label: const Text('Ver técnica en YouTube'),
            ),
          ],
        ),
      ),
    );
  }
}
