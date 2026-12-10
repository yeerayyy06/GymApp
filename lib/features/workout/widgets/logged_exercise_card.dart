import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/domain/pr.dart';
import '../../../core/domain/progression.dart';
import '../../../core/providers/exercise_notes_provider.dart';
import '../../../core/providers/settings_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/settings_service.dart';
import '../../../core/utils/weight_format.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../exercises/widgets/exercise_note_sheet.dart';
import '../../exercises/widgets/exercise_video_sheet.dart';
import '../../history/providers/history_providers.dart';
import '../data/workout_repository.dart';
import '../providers/rest_timer_provider.dart';
import '../providers/workout_providers.dart';
import 'plate_calculator_dialog.dart';
import 'progression_widgets.dart';
import 'record_toast.dart';

/// La serie "anterior" de cada fila, como en Strong: calentamientos con
/// calentamientos y series de trabajo con series de trabajo, por orden.
List<LoggedSetRow?> alignPreviousSets(
  List<LoggedSetRow> sets,
  List<LoggedSetRow> previous,
) {
  final warmups = [for (final s in previous) if (s.isWarmup) s];
  final working = [for (final s in previous) if (!s.isWarmup) s];
  var w = 0;
  var k = 0;
  final out = <LoggedSetRow?>[];
  for (final s in sets) {
    if (s.isWarmup) {
      out.add(w < warmups.length ? warmups[w] : null);
      w++;
    } else {
      out.add(k < working.length ? working[k] : null);
      k++;
    }
  }
  return out;
}

/// Ejercicio de la sesión activa con su tabla de series al estilo
/// Strong/Hevy: SERIE · ANTERIOR · KG · REPS · ✓. Cada fila se guarda al
/// momento (borrador hasta marcar ✓), así que nada se pierde si iOS
/// cierra la app.
class LoggedExerciseCard extends ConsumerWidget {
  const LoggedExerciseCard({
    super.key,
    required this.entry,
    required this.index,
    required this.count,
  });

  final LoggedExerciseWithDetails entry;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(settingsProvider);
    final unit = settings.weightUnit;
    final sets = ref.watch(setsProvider(entry.logged.id)).valueOrNull ?? const <LoggedSetRow>[];
    final prev = ref
        .watch(previousExerciseSetsProvider(
          (exerciseId: entry.exercise.id, excludingSessionId: entry.logged.sessionId),
        ))
        .valueOrNull;
    final previousByRow = alignPreviousSets(sets, prev?.sets ?? const <LoggedSetRow>[]);
    final records = ref.watch(prEventsProvider).valueOrNull ?? const {};
    final rest = settings.restSecondsFor(entry.exercise.id);
    final suggestion = ref.watch(progressionSuggestionProvider(_progressionKey)).valueOrNull;
    final note = ref.watch(exerciseNotesProvider.select((m) => m[entry.exercise.id]));
    final routineNote = ref.watch(routineNoteProvider(_progressionKey)).valueOrNull;
    LoggedSetRow? lastWorking;
    for (final s in sets) {
      if (!s.isWarmup) lastWorking = s;
    }
    final dismissed = ref.watch(dismissedRirPromptsProvider);
    final askRir = lastWorking != null &&
        lastWorking.isCompleted &&
        (lastWorking.rpe != null || !dismissed.contains(lastWorking.id));
    final subtitle = [
      if (entry.exercise.equipment != null) entry.exercise.equipment!,
      if (prev != null) 'Última vez: ${relativeDay(prev.sessionStartedAt, DateTime.now()).toLowerCase()}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => context.push(AppRoutes.historyExercise(entry.exercise.id)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.exercise.name, style: text.titleMedium),
                        if (subtitle.isNotEmpty)
                          Text(subtitle, style: text.labelMedium),
                      ],
                    ),
                  ),
                ),
                _RestChip(
                  seconds: rest,
                  onTap: () => _pickRest(context, ref, rest),
                ),
                Semantics(
                  button: true,
                  label: 'Opciones de ${entry.exercise.name}',
                  excludeSemantics: true,
                  onTap: () => _menu(context, ref, sets, suggestion),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _menu(context, ref, sets, suggestion),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
                      child: Icon(Icons.more_horiz_rounded, color: AppColors.label2),
                    ),
                  ),
                ),
              ],
            ),
            if (note != null)
              _NoteLine(
                icon: Icons.push_pin_rounded,
                text: note,
                semanticLabel: 'Nota fija: $note',
                onTap: () => showExerciseNoteSheet(context, exercise: entry.exercise),
              ),
            if (routineNote != null)
              _NoteLine(
                icon: Icons.format_list_bulleted_rounded,
                text: routineNote,
                semanticLabel: 'Nota de la rutina: $routineNote',
              ),
            if (suggestion != null)
              ProgressionHint(
                suggestion: suggestion,
                unit: unit,
                onTap: () => _pickIncrement(context, ref, sets, suggestion),
              ),
            const SizedBox(height: 12),
            _HeaderRow(unit: unit),
            const SizedBox(height: 4),
            for (var i = 0; i < sets.length; i++)
              _SetRow(
                key: ValueKey(sets[i].id),
                set: sets[i],
                label: _labelFor(sets, i),
                previous: previousByRow[i],
                unit: unit,
                isRecord: (records[sets[i].id] ?? const {}).isNotEmpty,
                exercise: entry.exercise,
                restSeconds: rest,
              ),
            if (askRir)
              RirPrompt(
                rpe: lastWorking.rpe,
                onChanged: (rir) {
                  HapticFeedback.selectionClick();
                  ref.read(workoutRepositoryProvider).updateSetRpe(
                        lastWorking!.id,
                        rir == null ? null : rpeFromRir(rir),
                      );
                },
                onDismiss: () => ref
                    .read(dismissedRirPromptsProvider.notifier)
                    .update((ids) => {...ids, lastWorking!.id}),
              ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _AddSetButton(onTap: () => _addSet(ref, sets)),
            ),
          ],
        ),
      ),
    );
  }

  ({String sessionId, String exerciseId}) get _progressionKey =>
      (sessionId: entry.logged.sessionId, exerciseId: entry.exercise.id);

  /// Salto de peso del ejercicio para la doble progresión.
  void _pickIncrement(
    BuildContext context,
    WidgetRef ref,
    List<LoggedSetRow> sets,
    ProgressionSuggestion? before,
  ) {
    final settings = ref.read(settingsProvider);
    final unit = settings.weightUnit;
    final custom = settings.exerciseIncrementGrams[entry.exercise.id];
    final fallback = defaultIncrementKg(
      entry.exercise.equipment,
      pounds: unit == WeightUnit.lbs,
    );
    const kgOptions = [1.0, 1.25, 2.0, 2.5, 5.0, 10.0];
    const lbOptions = [2.5, 5.0, 10.0, 20.0];
    showActionSheet(
      context,
      title: 'Incremento de peso · ${entry.exercise.name}',
      actions: [
        for (final v in unit == WeightUnit.kg ? kgOptions : lbOptions)
          SheetAction(
            label: formatWeight(unit.toKg(v), unit),
            icon: custom != null && (custom - unit.toKg(v) * 1000).abs() < 1
                ? Icons.check_rounded
                : null,
            onSelected: () => _setIncrement(ref, unit.toKg(v), sets, before),
          ),
        SheetAction(
          label: entry.exercise.equipment == null
              ? 'Por defecto (${formatWeight(fallback, unit)})'
              : 'Según el material (${formatWeight(fallback, unit)})',
          icon: custom == null ? Icons.check_rounded : null,
          onSelected: () => _setIncrement(ref, null, sets, before),
        ),
      ],
    );
  }

  /// Cambia el salto y, si hoy tocaba subir, rehace el peso de las series
  /// borrador que el usuario aún no ha tocado.
  Future<void> _setIncrement(
    WidgetRef ref,
    double? kg,
    List<LoggedSetRow> sets,
    ProgressionSuggestion? before,
  ) async {
    await ref.read(settingsProvider.notifier).setExerciseIncrementKg(entry.exercise.id, kg);
    if (before == null || !before.increasesWeight) return;
    final after = await ref.read(progressionSuggestionProvider(_progressionKey).future);
    if (after == null || !after.increasesWeight) return;
    final repo = ref.read(workoutRepositoryProvider);
    final working = [for (final s in sets) if (!s.isWarmup) s];
    for (var i = 0; i < working.length; i++) {
      final set = working[i];
      final planned = before.targetFor(i).weightKg;
      final next = after.targetFor(i).weightKg;
      if (set.isCompleted || (set.weightKg - planned).abs() > 0.001) continue;
      if ((next - planned).abs() > 0.001) {
        await repo.updateSetFields(set.id, weightKg: next);
      }
    }
  }

  /// Número de serie de trabajo (1, 2, 3…) o "C" para calentamiento.
  String _labelFor(List<LoggedSetRow> sets, int i) {
    if (sets[i].isWarmup) return 'C';
    var n = 0;
    for (var j = 0; j <= i; j++) {
      if (!sets[j].isWarmup) n++;
    }
    return '$n';
  }

  Future<void> _addSet(WidgetRef ref, List<LoggedSetRow> sets) async {
    HapticFeedback.selectionClick();
    final last = sets.isEmpty ? null : sets.last;
    await ref.read(workoutRepositoryProvider).addSet(
          loggedExerciseId: entry.logged.id,
          weightKg: last?.weightKg ?? 0,
          reps: last?.reps ?? 0,
          isWarmup: false,
          isCompleted: false,
        );
  }

  void _pickRest(BuildContext context, WidgetRef ref, int current) {
    const options = [30, 45, 60, 75, 90, 120, 150, 180, 240, 300];
    final notifier = ref.read(settingsProvider.notifier);
    showActionSheet(
      context,
      title: 'Descanso para ${entry.exercise.name}',
      actions: [
        for (final s in options)
          SheetAction(
            label: '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
            icon: s == current ? Icons.check_rounded : null,
            onSelected: () => notifier.setExerciseRestSeconds(entry.exercise.id, s),
          ),
        SheetAction(
          label: 'Usar el descanso por defecto',
          icon: Icons.restart_alt_rounded,
          onSelected: () => notifier.setExerciseRestSeconds(entry.exercise.id, null),
        ),
      ],
    );
  }

  void _menu(
    BuildContext context,
    WidgetRef ref,
    List<LoggedSetRow> sets,
    ProgressionSuggestion? suggestion,
  ) {
    final repo = ref.read(workoutRepositoryProvider);
    final lastWeight = sets.isEmpty ? 0.0 : sets.last.weightKg;
    final unit = ref.read(settingsProvider).weightUnit;
    final hasNote = ref.read(exerciseNotesProvider).containsKey(entry.exercise.id);
    showActionSheet(
      context,
      title: entry.exercise.name,
      actions: [
        SheetAction(
          label: hasNote ? 'Editar nota fija' : 'Añadir nota fija',
          subtitle: hasNote ? null : 'Se ve cada vez que hagas este ejercicio',
          icon: Icons.push_pin_outlined,
          onSelected: () => showExerciseNoteSheet(context, exercise: entry.exercise),
        ),
        SheetAction(
          label: 'Ver técnica',
          icon: Icons.play_circle_outline_rounded,
          onSelected: () => ExerciseVideoSheet.show(context, entry.exercise.name),
        ),
        SheetAction(
          label: 'Calculadora de discos',
          icon: Icons.calculate_outlined,
          onSelected: () => PlateCalculatorDialog.show(
            context,
            targetWeightKg: lastWeight > 0 ? lastWeight : 60,
          ),
        ),
        SheetAction(
          label: 'Historial del ejercicio',
          icon: Icons.show_chart_rounded,
          onSelected: () => context.push(AppRoutes.historyExercise(entry.exercise.id)),
        ),
        if (suggestion != null)
          SheetAction(
            label: 'Incremento de peso',
            subtitle: 'Ahora: ${formatWeight(suggestion.incrementKg, unit)} '
                'al llegar a ${suggestion.repsMax} reps',
            icon: Icons.fitness_center_rounded,
            onSelected: () => _pickIncrement(context, ref, sets, suggestion),
          ),
        if (index > 0)
          SheetAction(
            label: 'Mover arriba',
            icon: Icons.arrow_upward_rounded,
            onSelected: () => repo.moveLoggedExercise(
              sessionId: entry.logged.sessionId,
              loggedExerciseId: entry.logged.id,
              delta: -1,
            ),
          ),
        if (index < count - 1)
          SheetAction(
            label: 'Mover abajo',
            icon: Icons.arrow_downward_rounded,
            onSelected: () => repo.moveLoggedExercise(
              sessionId: entry.logged.sessionId,
              loggedExerciseId: entry.logged.id,
              delta: 1,
            ),
          ),
        SheetAction(
          label: 'Quitar ejercicio',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onSelected: () => repo.removeLoggedExercise(entry.logged.id),
        ),
      ],
    );
  }
}

/// Nota bajo el nombre del ejercicio: la fija del usuario (se edita al
/// tocarla) o la de la rutina.
class _NoteLine extends StatelessWidget {
  const _NoteLine({
    required this.icon,
    required this.text,
    required this.semanticLabel,
    this.onTap,
  });

  final IconData icon;
  final String text;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 8, right: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 14, color: AppColors.label3),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.label2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.unit});

  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppColors.label3,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        );
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Row(
        children: [
          SizedBox(width: 40, child: Text('SERIE', style: style)),
          Expanded(child: Text('ANTERIOR', style: style)),
          SizedBox(
            width: 70,
            child: Text(unit.label.toUpperCase(), style: style, textAlign: TextAlign.center),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 58,
            child: Text('REPS', style: style, textAlign: TextAlign.center),
          ),
          const SizedBox(width: 8),
          const SizedBox(width: 40),
        ],
      ),
    );
  }
}

/// Una fila de la tabla. Guarda los cambios de peso/reps al vuelo y al
/// marcar ✓ arranca el descanso y comprueba si es récord.
class _SetRow extends ConsumerStatefulWidget {
  const _SetRow({
    super.key,
    required this.set,
    required this.label,
    required this.previous,
    required this.unit,
    required this.isRecord,
    required this.exercise,
    required this.restSeconds,
  });

  final LoggedSetRow set;
  final String label;
  final LoggedSetRow? previous;
  final WeightUnit unit;
  final bool isRecord;
  final ExerciseRow exercise;
  final int restSeconds;

  @override
  ConsumerState<_SetRow> createState() => _SetRowState();
}

class _SetRowState extends ConsumerState<_SetRow> {
  late final TextEditingController _kg = TextEditingController(text: _kgText(widget.set));
  late final TextEditingController _reps = TextEditingController(text: _repsText(widget.set));
  final _kgFocus = FocusNode();
  final _repsFocus = FocusNode();
  Timer? _debounce;
  bool _invalid = false;

  String _kgText(LoggedSetRow s) {
    if (s.weightKg == 0 && !s.isCompleted) return '';
    return formatWeight(s.weightKg, widget.unit, includeUnit: false).replaceAll('.', ',');
  }

  String _repsText(LoggedSetRow s) => s.reps == 0 && !s.isCompleted ? '' : '${s.reps}';

  late final WorkoutRepository _repo;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(workoutRepositoryProvider);
    _kgFocus.addListener(_onFocus);
    _repsFocus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant _SetRow old) {
    super.didUpdateWidget(old);
    // Refleja cambios externos (copiar "anterior", unidades...) si no se
    // está escribiendo en ese campo.
    if (!_kgFocus.hasFocus && _parseKg(_kg.text) != widget.set.weightKg) {
      _kg.text = _kgText(widget.set);
    }
    if (!_repsFocus.hasFocus && (int.tryParse(_reps.text) ?? 0) != widget.set.reps) {
      _reps.text = _repsText(widget.set);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _flush();
    _kg.dispose();
    _reps.dispose();
    _kgFocus.dispose();
    _repsFocus.dispose();
    super.dispose();
  }

  double? _parseKg(String raw) {
    final t = raw.trim().replaceAll(',', '.');
    if (t.isEmpty) return 0;
    final v = double.tryParse(t);
    return v == null ? null : widget.unit.toKg(v);
  }

  void _onFocus() {
    // Al entrar en un campo se selecciona todo para sobrescribir de una
    // vez (como Strong); al salir de los dos, se guarda.
    for (final (focus, controller) in [(_kgFocus, _kg), (_repsFocus, _reps)]) {
      if (focus.hasFocus) {
        controller.selection =
            TextSelection(baseOffset: 0, extentOffset: controller.text.length);
      }
    }
    if (!_kgFocus.hasFocus && !_repsFocus.hasFocus) _flush();
  }

  void _onChanged() {
    if (_invalid) setState(() => _invalid = false);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _flush);
  }

  /// Guarda en la base de datos lo escrito (si cambió).
  void _flush() {
    _debounce?.cancel();
    final kg = _parseKg(_kg.text);
    final reps = int.tryParse(_reps.text.trim()) ?? 0;
    final changedKg = kg != null && (kg - widget.set.weightKg).abs() > 0.0001;
    final changedReps = reps != widget.set.reps;
    if (!changedKg && !changedReps) return;
    _repo.updateSetFields(
      widget.set.id,
      weightKg: changedKg ? kg : null,
      reps: changedReps ? reps : null,
    );
  }

  Future<void> _toggleComplete() async {
    final set = widget.set;
    if (set.isCompleted) {
      HapticFeedback.selectionClick();
      await _repo.updateSetFields(set.id, isCompleted: false);
      return;
    }
    // Campos vacíos: se usa lo de la última vez (como Strong).
    var kg = _parseKg(_kg.text) ?? set.weightKg;
    var reps = int.tryParse(_reps.text.trim()) ?? 0;
    final prev = widget.previous;
    if (_kg.text.trim().isEmpty && prev != null) kg = prev.weightKg;
    if (reps <= 0 && prev != null) reps = prev.reps;
    if (reps <= 0) {
      HapticFeedback.heavyImpact();
      setState(() => _invalid = true);
      _repsFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    HapticFeedback.mediumImpact();
    _debounce?.cancel();
    await _repo.updateSetFields(set.id, weightKg: kg, reps: reps, isCompleted: true);
    if (set.isWarmup) return;

    AudioService.warmUp();
    ref.read(restTimerProvider.notifier).start(
          duration: Duration(seconds: widget.restSeconds),
          exerciseId: widget.exercise.id,
          exerciseName: widget.exercise.name,
        );
    final kinds = await ref.read(historyRepositoryProvider).prKindsForSet(set.id);
    if (kinds.isNotEmpty && mounted) {
      showRecordToast(
        context,
        exerciseName: widget.exercise.name,
        detail: '${formatWeight(kg, widget.unit)} × $reps',
        isWeight: kinds.contains(PrKind.weight),
      );
    }
  }

  void _copyPrevious() {
    final prev = widget.previous;
    if (prev == null || widget.set.isCompleted) return;
    HapticFeedback.selectionClick();
    _repo.updateSetFields(widget.set.id, weightKg: prev.weightKg, reps: prev.reps);
  }

  void _setTypeMenu() {
    final set = widget.set;
    showActionSheet(
      context,
      title: 'Serie ${widget.label}',
      actions: [
        SheetAction(
          label: set.isWarmup ? 'Marcar como serie de trabajo' : 'Marcar como calentamiento',
          subtitle: set.isWarmup ? null : 'No cuenta para volumen ni récords',
          icon: Icons.local_fire_department_outlined,
          onSelected: () => _repo.updateSetFields(set.id, isWarmup: !set.isWarmup),
        ),
        SheetAction(
          label: 'Eliminar serie',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onSelected: () => _repo.deleteSet(set.id),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final set = widget.set;
    final done = set.isCompleted;
    final prev = widget.previous;
    final prevLabel = prev == null
        ? '—'
        : '${formatWeight(prev.weightKg, widget.unit, includeUnit: false).replaceAll('.', ',')} × ${prev.reps}';

    final row = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.fromLTRB(0, 4, 6, 4),
      decoration: BoxDecoration(
        color: done ? AppColors.green.withValues(alpha: 0.13) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _setTypeMenu,
              child: Semantics(
                button: true,
                label: 'Serie ${widget.label}',
                excludeSemantics: true,
                onTap: _setTypeMenu,
                child: Container(
                  height: 32,
                  margin: const EdgeInsets.only(right: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.fill4,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: widget.isRecord
                      ? const Icon(Icons.emoji_events_rounded, size: 16, color: AppColors.record)
                      : Text(
                          widget.label,
                          style: text.titleSmall?.tabular.copyWith(
                            color: set.isWarmup ? AppColors.orange : AppColors.label,
                          ),
                        ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _copyPrevious,
              child: Text(
                prevLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.tabular.copyWith(color: AppColors.label3),
              ),
            ),
          ),
          SizedBox(
            width: 70,
            child: _CellField(
              controller: _kg,
              focusNode: _kgFocus,
              hint: prev == null ? '0' : formatWeight(prev.weightKg, widget.unit, includeUnit: false).replaceAll('.', ','),
              decimal: true,
              done: done,
              onChanged: _onChanged,
              onSubmitted: () => _repsFocus.requestFocus(),
              semantic: 'Peso serie ${widget.label}',
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 58,
            child: _CellField(
              controller: _reps,
              focusNode: _repsFocus,
              hint: prev == null ? '0' : '${prev.reps}',
              decimal: false,
              done: done,
              invalid: _invalid,
              onChanged: _onChanged,
              onSubmitted: _flush,
              semantic: 'Repeticiones serie ${widget.label}',
            ),
          ),
          const SizedBox(width: 8),
          _CheckButton(done: done, onTap: _toggleComplete, label: widget.label),
        ],
      ),
    );

    return Dismissible(
      key: ValueKey('dismiss-${set.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.red,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        child: const Icon(Icons.delete_rounded, color: Colors.white, size: 20),
      ),
      onDismissed: (_) => _repo.deleteSet(set.id),
      child: row,
    );
  }
}

class _CellField extends StatelessWidget {
  const _CellField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.decimal,
    required this.done,
    required this.onChanged,
    required this.onSubmitted,
    required this.semantic,
    this.invalid = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final bool decimal;
  final bool done;
  final bool invalid;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;
  final String semantic;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      textField: true,
      label: semantic,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        textInputAction: decimal ? TextInputAction.next : TextInputAction.done,
        inputFormatters: [
          FilteringTextInputFormatter.allow(decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]')),
          LengthLimitingTextInputFormatter(decimal ? 6 : 3),
        ],
        style: text.titleMedium?.tabular,
        onChanged: (_) => onChanged(),
        onSubmitted: (_) => onSubmitted(),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: text.titleMedium?.tabular.copyWith(color: AppColors.label4),
          filled: true,
          fillColor: done ? Colors.transparent : AppColors.fill4,
          contentPadding: const EdgeInsets.symmetric(vertical: 7),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: invalid
                ? const BorderSide(color: AppColors.red, width: 1.2)
                : BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _CheckButton extends StatelessWidget {
  const _CheckButton({required this.done, required this.onTap, required this.label});

  final bool done;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return GlassPress(
      onTap: onTap,
      pressedScale: 1.15,
      haptic: false,
      semanticLabel: done ? 'Desmarcar serie $label' : 'Completar serie $label',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 40,
        height: 32,
        decoration: BoxDecoration(
          color: done ? AppColors.green : AppColors.fill3,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.check_rounded,
          size: 20,
          color: done ? Colors.black : AppColors.label2,
        ),
      ),
    );
  }
}

class _AddSetButton extends StatelessWidget {
  const _AddSetButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Añadir serie',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.fill4,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add_rounded, size: 18, color: AppColors.label),
              const SizedBox(width: 6),
              Text('Añadir serie', style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _RestChip extends StatelessWidget {
  const _RestChip({required this.seconds, required this.onTap});

  final int seconds;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Semantics(
      button: true,
      label: 'Descanso $label',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.fill4,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, size: 14, color: AppColors.label2),
              const SizedBox(width: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.tabular.copyWith(
                      color: AppColors.label,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
