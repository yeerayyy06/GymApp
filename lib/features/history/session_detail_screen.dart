import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/database/app_database.dart';
import '../../core/domain/progression.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/services/settings_service.dart';
import '../../core/utils/one_rep_max.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/session_title.dart';
import '../../shared/widgets/action_sheet.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/skeleton.dart';
import '../workout/providers/workout_providers.dart';
import 'data/history_models.dart';
import 'providers/history_providers.dart';
import 'widgets/pr_kinds.dart';

class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.sessionId});

  final String sessionId;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Eliminar entrenamiento',
      message: 'Se borrarán la sesión y todas sus series. No se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await ref.read(historyRepositoryProvider).deleteSession(sessionId);
    if (context.mounted) context.pop();
  }

  Future<void> _repeat(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(workoutRepositoryProvider);
    final active = await repo.getActiveSession();
    if (!context.mounted) return;
    if (active != null) {
      final ok = await confirmAction(
        context,
        title: 'Hay un entrenamiento en curso',
        message: 'Para repetir este se descartará el que tienes abierto.',
        confirmLabel: 'Descartar y repetir',
        destructive: true,
      );
      if (!ok || !context.mounted) return;
      await repo.cancelSession(active.id);
    }
    await repo.repeatSession(sessionId);
    if (context.mounted) context.go(AppRoutes.workout);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(sessionDetailProvider(sessionId));
    final detail = detailAsync.valueOrNull;
    final title = detail == null
        ? 'Entrenamiento'
        : watchSessionTitle(ref, detail.session);

    return LargeTitlePage(
      showBack: true,
      title: title,
      eyebrow: detail == null
          ? null
          : '${longDate(detail.session.startedAt)} · ${clock(detail.session.startedAt)}',
      actions: [
        GlassIconButton(
          icon: Icons.more_horiz_rounded,
          label: 'Más opciones',
          onPressed: detail == null
              ? null
              : () => showActionSheet(
                    context,
                    actions: [
                      SheetAction(
                        label: 'Repetir entrenamiento',
                        icon: Icons.replay_rounded,
                        onSelected: () => _repeat(context, ref),
                      ),
                      SheetAction(
                        label: 'Eliminar entrenamiento',
                        icon: Icons.delete_outline_rounded,
                        destructive: true,
                        onSelected: () => _delete(context, ref),
                      ),
                    ],
                  ),
        ),
      ],
      slivers: detailAsync.when(
        loading: () => const [SliverToBoxAdapter(child: _DetailSkeleton())],
        error: (e, _) => [SliverToBoxAdapter(child: Text('Error: $e'))],
        data: (d) {
          if (d == null) {
            return const [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Este entrenamiento ya no existe.'),
                ),
              ),
            ];
          }
          return _content(context, ref, d);
        },
      ),
    );
  }

  List<Widget> _content(BuildContext context, WidgetRef ref, SessionDetail d) {
    final unit = ref.watch(settingsProvider).weightUnit;
    final prs = ref.watch(prLabelsProvider);
    final records = d.exercises
        .expand((e) => e.sets)
        .where((s) => (prs[s.id] ?? const {}).isNotEmpty)
        .length;
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatRow(
                  stats: [
                    StatItem('Duración', durationLabel(d.duration)),
                    StatItem('Volumen', formatVolumeInUnit(d.totalVolumeKg, unit)),
                    StatItem('Series', '${d.totalSets}'),
                  ],
                ),
                if (records > 0) ...[
                  const SizedBox(height: 12),
                  Tag(
                    records == 1 ? '1 récord' : '$records récords',
                    color: AppColors.record,
                    icon: Icons.emoji_events_rounded,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      if (d.exercises.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text('Este entrenamiento no tiene ejercicios.'),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 12, AppSpace.page, 0),
          sliver: SliverList.separated(
            itemCount: d.exercises.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _ExerciseBlock(
              detail: d.exercises[i],
              unit: unit,
              prKinds: prs,
            ),
          ),
        ),
      SliverToBoxAdapter(child: _NotesCard(session: d.session)),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.page, 16, AppSpace.page, 0),
          child: FilledButton.tonalIcon(
            onPressed: () => _repeat(context, ref),
            icon: const Icon(Icons.replay_rounded, size: 20),
            label: const Text('Repetir entrenamiento'),
          ),
        ),
      ),
    ];
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
      child: Column(
        children: [
          SizedBox(height: 8),
          SkeletonCard(height: 76),
          SizedBox(height: 12),
          SkeletonCard(height: 180),
          SizedBox(height: 10),
          SkeletonCard(height: 180),
        ],
      ),
    );
  }
}

class _ExerciseBlock extends StatelessWidget {
  const _ExerciseBlock({
    required this.detail,
    required this.unit,
    required this.prKinds,
  });

  final LoggedExerciseDetail detail;
  final WeightUnit unit;
  final Map<String, Set<PrLabel>> prKinds;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    var working = 0;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      onTap: () => context.push(AppRoutes.historyExercise(detail.exercise.id)),
      semanticLabel: 'Historial de ${detail.exercise.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(detail.exercise.name, style: text.titleMedium),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 22, color: AppColors.label3),
            ],
          ),
          Text(
            '${detail.sets.length} ${detail.sets.length == 1 ? 'serie' : 'series'} · '
            '${formatVolumeInUnit(detail.exerciseVolumeKg, unit)}',
            style: text.labelMedium,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(width: 50, child: Text('SERIE', style: _head(text))),
              Expanded(child: Text('PESO × REPS', style: _head(text))),
              Text('1RM EST.', style: _head(text)),
            ],
          ),
          const SizedBox(height: 4),
          for (final s in detail.sets)
            _SetLine(
              set: s,
              label: s.isWarmup ? 'C' : '${++working}',
              unit: unit,
              kinds: prKinds[s.id] ?? const {},
            ),
        ],
      ),
    );
  }

  TextStyle? _head(TextTheme text) => text.labelSmall?.copyWith(
        color: AppColors.label3,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      );
}

class _SetLine extends StatelessWidget {
  const _SetLine({
    required this.set,
    required this.label,
    required this.unit,
    required this.kinds,
  });

  final LoggedSetRow set;
  final String label;
  final WeightUnit unit;
  final Set<PrLabel> kinds;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final est = estimatedOneRepMax(weightKg: set.weightKg, reps: set.reps);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: Text(
              label,
              style: text.bodyMedium?.tabular.copyWith(
                color: set.isWarmup ? AppColors.orange : AppColors.label2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${formatWeight(set.weightKg, unit)} × ${set.reps}',
                  ),
                  if (set.rpe != null)
                    TextSpan(
                      text: '   RIR ${formatRir(set.rpe!)}',
                      style: text.labelMedium,
                    ),
                ],
              ),
              style: text.bodyLarge?.tabular,
            ),
          ),
          if (kinds.isNotEmpty)
            Tag(
              kinds.contains(PrLabel.weight) ? 'Récord' : 'Récord 1RM',
              color: AppColors.record,
              icon: Icons.emoji_events_rounded,
            )
          else if (!set.isWarmup)
            Text(
              formatWeight(est, unit),
              style: text.labelMedium?.tabular,
            ),
        ],
      ),
    );
  }
}

class _NotesCard extends ConsumerStatefulWidget {
  const _NotesCard({required this.session});

  final WorkoutSessionRow session;

  @override
  ConsumerState<_NotesCard> createState() => _NotesCardState();
}

class _NotesCardState extends ConsumerState<_NotesCard> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.session.notes ?? '');
  bool _editing = false;

  @override
  void didUpdateWidget(covariant _NotesCard old) {
    super.didUpdateWidget(old);
    if (!_editing && widget.session.notes != old.session.notes) {
      _controller.text = widget.session.notes ?? '';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(historyRepositoryProvider)
        .updateSessionNotes(widget.session.id, _controller.text.trim());
    if (mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final notes = widget.session.notes?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        onTap: _editing ? null : () => setState(() => _editing = true),
        semanticLabel: 'Notas',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Notas', style: text.titleSmall)),
                if (_editing)
                  GestureDetector(
                    onTap: _save,
                    child: Text(
                      'Guardar',
                      style: text.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (_editing)
              TextField(
                controller: _controller,
                autofocus: true,
                maxLines: 5,
                minLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Sensaciones, técnica, cómo dormiste…',
                ),
              )
            else
              Text(
                notes.isEmpty ? 'Toca para añadir una nota' : notes,
                style: text.bodyMedium?.copyWith(
                  color: notes.isEmpty ? AppColors.label3 : AppColors.label,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
