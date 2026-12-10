import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/providers/exercise_notes_provider.dart';
import '../../../shared/widgets/liquid_glass.dart';

/// Edita la nota fija de un ejercicio: se ve cada vez que lo haces.
Future<void> showExerciseNoteSheet(
  BuildContext context, {
  required ExerciseRow exercise,
}) {
  return showGlassSheet<void>(
    context: context,
    builder: (_) => ExerciseNoteSheet(exercise: exercise),
  );
}

class ExerciseNoteSheet extends ConsumerStatefulWidget {
  const ExerciseNoteSheet({super.key, required this.exercise});

  final ExerciseRow exercise;

  @override
  ConsumerState<ExerciseNoteSheet> createState() => _ExerciseNoteSheetState();
}

class _ExerciseNoteSheetState extends ConsumerState<ExerciseNoteSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: ref.read(exerciseNotesProvider)[widget.exercise.id] ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save(String text) async {
    await ref
        .read(exerciseNotesProvider.notifier)
        .setNote(widget.exercise.id, text);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final primary = Theme.of(context).colorScheme.primary;
    final hasNote = ref.watch(
      exerciseNotesProvider.select((m) => m.containsKey(widget.exercise.id)),
    );
    // Sube con el teclado.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(8, 2, 8, 12 + keyboard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancelar'),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text('Nota fija', style: text.titleSmall),
                    Text(
                      widget.exercise.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelMedium,
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _save(_controller.text),
                child: Text(
                  'Guardar',
                  style: TextStyle(color: primary, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextField(
              controller: _controller,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: ExerciseNotesNotifier.maxLength,
              textCapitalization: TextCapitalization.sentences,
              style: text.bodyLarge,
              decoration: InputDecoration(
                hintText: 'Asiento en 4, agarre abierto, bajar en 3 s…',
                hintStyle: text.bodyLarge?.copyWith(color: AppColors.label3),
                filled: true,
                fillColor: AppColors.fill4,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
            child: Text(
              'Se verá cada vez que hagas este ejercicio.',
              style: text.labelMedium?.copyWith(color: AppColors.label3),
            ),
          ),
          if (hasNote)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _save(''),
                child: const Text(
                  'Borrar nota',
                  style: TextStyle(color: AppColors.red),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
