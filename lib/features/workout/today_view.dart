import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/domain/progression.dart';
import '../../core/providers/clock_provider.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/services/settings_service.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/skeleton.dart';
import '../history/data/history_models.dart';
import '../history/providers/history_providers.dart';
import '../routines/data/routine_models.dart';
import '../routines/providers/routine_providers.dart';
import 'providers/today_providers.dart';
import 'widgets/progression_widgets.dart';

/// Hoy, sin entreno abierto: qué toca, cómo vas esta semana y tu último
/// récord. El estado lo cuentan el brillo de fondo y una frase con
/// datos, no una etiqueta.
class TodayView extends ConsumerWidget {
  const TodayView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final unit = ref.watch(settingsProvider).weightUnit;
    final routinesAsync = ref.watch(routinesProvider);
    final next = ref.watch(nextRoutineProvider).valueOrNull;
    final sessions =
        ref.watch(sessionSummariesProvider).valueOrNull ?? const <SessionSummary>[];
    final week = _thisWeek(sessions, now);
    final today = week
        .where((s) => daysBetween(s.session.startedAt, now) == 0)
        .toList(growable: false);
    final intro = _intro(
      next: next,
      sessions: sessions,
      week: week,
      today: today,
      now: now,
      unit: unit,
    );
    final routines = routinesAsync.valueOrNull ?? const <RoutineWithExercises>[];

    return LargeTitlePage(
      eyebrow: capitalize(longDate(now)),
      title: intro.title,
      compactTitle: 'Hoy',
      lede: Text.rich(
        TextSpan(children: intro.lede),
        style: AppText.lede,
      ),
      actions: [
        GlassIconButton(
          icon: Icons.format_list_bulleted_rounded,
          label: 'Rutinas',
          onPressed: () => context.push('/workout/routines'),
        ),
      ],
      slivers: [
        if (routinesAsync.isLoading && routines.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(AppSpace.page, 20, AppSpace.page, 0),
              child: SkeletonCard(height: 260),
            ),
          )
        else if (next != null)
          SliverToBoxAdapter(child: _PlanPanel(routine: next))
        else
          const SliverToBoxAdapter(child: _NoRoutines()),
        SliverToBoxAdapter(child: _WeekBars(week: week, plannedToday: next != null && today.isEmpty)),
        const SliverToBoxAdapter(child: _RecordLine()),
        SliverToBoxAdapter(
          child: _OtherRoutines(
            routines: [
              for (final r in routines)
                if (r.routine.id != next?.routine.id) r,
            ],
          ),
        ),
      ],
    );
  }
}

List<SessionSummary> _thisWeek(List<SessionSummary> sessions, DateTime now) {
  final monday = mondayOf(now);
  return sessions
      .where((s) => !s.session.startedAt.isBefore(monday))
      .toList(growable: false);
}

TextSpan _strong(String text, {Color color = AppColors.label}) => TextSpan(
      text: text,
      style: TextStyle(fontWeight: FontWeight.w600, color: color),
    );

String _entrenos(int n) => n == 1 ? '1 entreno' : '$n entrenos';

/// Titular y frase de Hoy según lo que ha pasado.
({String title, List<InlineSpan> lede}) _intro({
  required RoutineWithExercises? next,
  required List<SessionSummary> sessions,
  required List<SessionSummary> week,
  required List<SessionSummary> today,
  required DateTime now,
  required WeightUnit unit,
}) {
  if (today.isNotEmpty) {
    final time = today.fold(Duration.zero, (a, s) => a + s.duration);
    final volume = today.fold(0.0, (a, s) => a + s.totalVolumeKg);
    return (
      title: 'Hecho por hoy',
      lede: [
        const TextSpan(text: 'Has entrenado '),
        _strong(durationLabel(time)),
        if (volume > 0) ...[
          const TextSpan(text: ' y movido '),
          _strong(formatVolumeInUnit(volume, unit)),
        ],
        const TextSpan(text: '.'),
        if (next != null) ...[
          const TextSpan(text: ' Lo siguiente: '),
          _strong(next.routine.name),
          const TextSpan(text: '.'),
        ],
      ],
    );
  }

  final weekPart = week.isEmpty
      ? const [TextSpan(text: ' Es tu primer entreno de la semana.')]
      : [
          const TextSpan(text: ' Llevas '),
          _strong(_entrenos(week.length)),
          const TextSpan(text: ' esta semana.'),
        ];

  if (next != null) {
    final name = next.routine.name;
    final last = lastDoneByRoutineDay(sessions)[next.dayId];
    final days = last == null ? null : daysBetween(last, now);
    return (
      title: 'Toca $name',
      lede: [
        if (days == null)
          TextSpan(text: 'Primera vez con $name.')
        else if (days <= 1) ...[
          TextSpan(text: 'Hiciste $name '),
          _strong(days == 0 ? 'hoy' : 'ayer'),
          const TextSpan(text: '.'),
        ] else ...[
          const TextSpan(text: 'Hace '),
          _strong('$days días'),
          TextSpan(text: ' de tu último $name.'),
        ],
        ...weekPart,
      ],
    );
  }

  if (sessions.isEmpty) {
    return (
      title: 'Primer entreno',
      lede: const [
        TextSpan(text: 'Empieza un entreno libre o crea tu primera rutina.'),
      ],
    );
  }
  return (
    title: 'Toca entrenar',
    lede: week.isEmpty
        ? const [TextSpan(text: 'Aún no has entrenado esta semana.')]
        : [
            const TextSpan(text: 'Llevas '),
            _strong(_entrenos(week.length)),
            const TextSpan(text: ' esta semana.'),
          ],
  );
}

/// La sesión de hoy: cada ejercicio con lo que toca levantar.
class _PlanPanel extends ConsumerWidget {
  const _PlanPanel({required this.routine});

  final RoutineWithExercises routine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider).weightUnit;
    final plan = ref.watch(routinePlanProvider(routine.routine.id)).valueOrNull;
    final sessions =
        ref.watch(sessionSummariesProvider).valueOrNull ?? const <SessionSummary>[];
    final minutes = _estimatedMinutes(routine, sessions);
    final count = routine.exerciseCount;
    final text = Theme.of(context).textTheme;

    final rows = plan ??
        [
          for (final e in routine.exercises)
            PlannedExercise(
              exerciseId: e.exercise.id,
              name: e.exercise.name,
              sets: e.routineExercise.targetSets,
              repsMin: e.routineExercise.targetRepsMin,
              repsMax: e.routineExercise.targetRepsMax,
            ),
        ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 20, AppSpace.page, 0),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      routine.routine.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 22,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    count == 0
                        ? 'Sin ejercicios'
                        : '${count == 1 ? '1 ejercicio' : '$count ejercicios'}, unos $minutes min',
                    style: text.bodySmall?.copyWith(fontSize: 14),
                  ),
                ],
              ),
            ),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  'Añade ejercicios a la rutina desde Rutinas.',
                  style: text.bodySmall,
                ),
              ),
            for (final p in rows) _PlanRow(planned: p, unit: unit),
          ],
        ),
      ),
    );
  }
}

/// Minutos de la rutina: la media de las últimas veces o, si nunca se
/// ha hecho, unos 2,5 min por serie. Redondeado a 5.
int _estimatedMinutes(
  RoutineWithExercises routine,
  List<SessionSummary> sessions,
) {
  final past = [
    for (final s in sessions)
      if (s.session.routineDayId != null &&
          s.session.routineDayId == routine.dayId &&
          s.duration.inMinutes >= 5)
        s.duration.inMinutes,
  ].take(3).toList(growable: false);
  final raw = past.isEmpty
      ? routine.totalTargetSets * 2.5
      : past.reduce((a, b) => a + b) / past.length;
  return math.max(5, (raw / 5).round() * 5);
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.planned, required this.unit});

  final PlannedExercise planned;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = planned.suggestion;
    final reps = planned.repsMin == planned.repsMax
        ? '${planned.sets} × ${planned.repsMin}'
        : '${planned.sets} × ${planned.repsMin}–${planned.repsMax}';
    final up = s?.increasesWeight ?? false;
    final hold = s?.advice == ProgressionAdvice.holdAfterFailure;
    final note = s != null && (up || hold) ? progressionHintText(s, unit) : null;
    final numbers = const TextStyle(
      fontFamily: AppFonts.numbers,
      fontSize: 18,
      height: 1.2,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    final Widget weight;
    final String weightSpoken;
    if (s == null) {
      weight = Text('—', style: numbers.copyWith(color: AppColors.label3));
      weightSpoken = 'sin marca previa';
    } else if (planned.isBodyweight) {
      weight = Text('corporal',
          style: text.bodySmall?.copyWith(fontSize: 14, color: AppColors.label2));
      weightSpoken = 'peso corporal';
    } else {
      final kg = planned.weightKg ??
          s.targets.map((t) => t.weightKg).reduce(math.max);
      weightSpoken = formatWeight(kg, unit);
      weight = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (up) ...[
            const Icon(Icons.arrow_upward_rounded,
                size: 14, color: AppColors.readyText),
            const SizedBox(width: 2),
          ],
          Text(
            formatWeight(kg, unit),
            style: numbers.copyWith(
              fontWeight: FontWeight.w700,
              color: up ? AppColors.readyText : AppColors.label,
            ),
          ),
        ],
      );
    }

    return MergeSemantics(
      child: Semantics(
        label: '${planned.name}: ${reps.replaceAll('×', 'por').replaceAll('–', ' a ')}, $weightSpoken'
            '${note == null ? '' : '. $note'}',
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.hairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        planned.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall?.copyWith(fontSize: 16),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 74,
                      child: Text(
                        reps,
                        maxLines: 1,
                        style: numbers.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.label2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 80,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(fit: BoxFit.scaleDown, child: weight),
                      ),
                    ),
                  ],
                ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      note,
                      style: text.bodySmall?.copyWith(
                        color: up ? AppColors.readyText : AppColors.activeText,
                      ),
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

/// La semana en barras por día (volumen), con hoy discontinuo si toca
/// entrenar, más la racha y el total.
class _WeekBars extends ConsumerWidget {
  const _WeekBars({required this.week, required this.plannedToday});

  final List<SessionSummary> week;
  final bool plannedToday;

  static const _barsHeight = 60.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final unit = ref.watch(settingsProvider).weightUnit;
    final streak = ref.watch(currentWeekStreakProvider).valueOrNull ?? 0;
    final text = Theme.of(context).textTheme;

    final perDay = List<double>.filled(7, 0);
    final trained = List<bool>.filled(7, false);
    for (final s in week) {
      final i = s.session.startedAt.weekday - 1;
      perDay[i] += s.totalVolumeKg;
      trained[i] = true;
    }
    final todayIndex = now.weekday - 1;
    final done = [for (var i = 0; i < 7; i++) if (trained[i]) perDay[i]];
    final plannedVolume = done.isEmpty
        ? 1.0
        : done.reduce((a, b) => a + b) / done.length;
    final maxVolume = [
      ...perDay,
      if (plannedToday) plannedVolume,
      1.0,
    ].reduce(math.max);
    final total = perDay.fold(0.0, (a, b) => a + b);

    final spoken = [
      for (var i = 0; i < 7; i++)
        if (trained[i])
          '${weekdayName(mondayOf(now).add(Duration(days: i)))} ${formatVolumeInUnit(perDay[i], unit)}',
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page + 4, 26, AppSpace.page + 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: spoken.isEmpty
                ? 'Esta semana aún no has entrenado'
                : 'Esta semana: ${spoken.join(', ')}',
            excludeSemantics: true,
            child: SizedBox(
              height: _barsHeight + 22,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _Bar(
                            height: trained[i]
                                ? math.max(8, _barsHeight * perDay[i] / maxVolume)
                                : (plannedToday && i == todayIndex)
                                    ? math.max(
                                        14, _barsHeight * plannedVolume / maxVolume)
                                    : 4,
                            kind: trained[i]
                                ? _BarKind.done
                                : (plannedToday && i == todayIndex)
                                    ? _BarKind.planned
                                    : _BarKind.empty,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            weekdayInitials[i],
                            style: text.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: i == todayIndex
                                  ? AppColors.readyText
                                  : AppColors.label3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  streak <= 0
                      ? const TextSpan(text: 'Empieza tu racha')
                      : TextSpan(children: [
                          _strong(streak == 1 ? '1 semana' : '$streak semanas'),
                          TextSpan(text: streak == 1 ? ' seguida' : ' seguidas'),
                        ]),
                  style: text.bodyMedium?.copyWith(color: AppColors.label2),
                ),
              ),
              Text.rich(
                total <= 0
                    ? const TextSpan(text: 'Sin volumen esta semana')
                    : TextSpan(children: [
                        _strong(formatVolumeInUnit(total, unit)),
                        const TextSpan(text: ' esta semana'),
                      ]),
                style: text.bodyMedium?.copyWith(color: AppColors.label2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _BarKind { done, planned, empty }

class _Bar extends StatelessWidget {
  const _Bar({required this.height, required this.kind});

  final double height;
  final _BarKind kind;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: switch (kind) {
        _BarKind.done => const DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.ready,
              borderRadius: BorderRadius.all(Radius.circular(6)),
            ),
          ),
        _BarKind.planned => CustomPaint(painter: _DashedBarPainter()),
        _BarKind.empty => const DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xFF2C2C2E),
              borderRadius: BorderRadius.all(Radius.circular(2)),
            ),
          ),
      },
    );
  }
}

/// Barra de hoy, aún por hacer: contorno discontinuo verde azulado.
class _DashedBarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.75),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = AppColors.ready.withValues(alpha: 0.08),
    );
    final stroke = Paint()
      ..color = AppColors.readyText.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 4), stroke);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBarPainter oldDelegate) => false;
}

/// Último récord de las dos últimas semanas, contado como una frase.
class _RecordLine extends ConsumerWidget {
  const _RecordLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final unit = ref.watch(settingsProvider).weightUnit;
    final prs = ref.watch(recentPRsProvider).valueOrNull ?? const <PrEvent>[];
    final pr = prs
        .where((p) {
          final d = daysBetween(p.when, now);
          return d >= 0 && d < 14;
        })
        .firstOrNull;
    if (pr == null) return const SizedBox.shrink();

    final days = daysBetween(pr.when, now);
    final exercise = _lowerFirst(pr.exercise.name);
    final lead = switch (days) {
      0 => 'Hoy has batido tu récord de $exercise: ',
      1 => 'Ayer batiste tu récord de $exercise: ',
      < 7 => 'El ${weekdayName(pr.when)} batiste tu récord de $exercise: ',
      _ => 'El ${shortDate(pr.when, now: now)} batiste tu récord de $exercise: ',
    };
    final value = pr.weightKg > 0
        ? '${formatWeight(pr.weightKg, unit)} × ${pr.reps}'
        : '${pr.reps} repeticiones';
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page + 4, 18, AppSpace.page + 4, 0),
      child: Semantics(
        button: true,
        label: '$lead$value',
        hint: 'Abre el historial del ejercicio',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.push(AppRoutes.historyExercise(pr.exercise.id)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.hairline)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.record,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: lead),
                        _strong(value, color: AppColors.record),
                      ]),
                      style: text.bodyLarge?.copyWith(
                        fontSize: 16,
                        color: AppColors.label2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right_rounded,
                      size: 20, color: AppColors.label3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Press de banca" → "press de banca" (respeta siglas como "RDL").
String _lowerFirst(String s) {
  if (s.length < 2) return s.toLowerCase();
  final second = s[1];
  if (second.toUpperCase() == second && second.toLowerCase() != second) {
    return s;
  }
  return '${s[0].toLowerCase()}${s.substring(1)}';
}

/// El resto de rutinas y el entreno libre, como una lista fina.
class _OtherRoutines extends ConsumerWidget {
  const _OtherRoutines({required this.routines});

  final List<RoutineWithExercises> routines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          routines.isEmpty ? 'Más opciones' : 'Otras rutinas',
          actionLabel: 'Editar',
          onAction: () => context.push('/workout/routines'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.page + 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in routines)
                _StartRow(
                  title: r.routine.name,
                  subtitle:
                      '${r.exerciseCount == 1 ? '1 ejercicio' : '${r.exerciseCount} ejercicios'}, ${r.totalTargetSets} series',
                  onStart: () => startTraining(ref, routine: r),
                ),
              _StartRow(
                title: 'Entreno libre',
                subtitle: 'Sin rutina: añade ejercicios sobre la marcha',
                onStart: () => startTraining(ref),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StartRow extends StatelessWidget {
  const _StartRow({
    required this.title,
    required this.subtitle,
    required this.onStart,
  });

  final String title;
  final String subtitle;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(fontSize: 16)),
                  const SizedBox(height: 1),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onStart,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.readyText,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Text('Empezar', semanticsLabel: 'Empezar $title'),
            ),
          ],
        ),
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
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 20, AppSpace.page, 0),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Crea tu primera rutina'.toUpperCase(),
              semanticsLabel: 'Crea tu primera rutina',
              style: AppText.section,
            ),
            const SizedBox(height: 6),
            Text(
              'Guarda ejercicios y series, y la app te dirá qué toca cada día y cuánto subir.',
              style: text.bodyMedium?.copyWith(color: AppColors.label2),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: () => context.push('/workout/routines/new'),
                    child: const Text('Crear rutina'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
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
