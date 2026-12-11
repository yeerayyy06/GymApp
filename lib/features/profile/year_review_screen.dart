import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/domain/muscle_color.dart';
import '../../core/domain/muscle_group.dart';
import '../../core/domain/streak.dart';
import '../../core/domain/year_review.dart';
import '../../core/providers/clock_provider.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/services/settings_service.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/widgets/action_sheet.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/skeleton.dart';
import 'providers/year_review_providers.dart';
import 'widgets/year_share_sheet.dart';

/// «Tu 2026»: el año de entrenamiento en cifras (del 1 de enero a hoy si
/// aún no ha terminado).
class YearReviewScreen extends ConsumerWidget {
  const YearReviewScreen({super.key, required this.year});

  final int year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(yearReviewProvider(year));
    final years = ref.watch(reviewYearsProvider);
    final unit = ref.watch(settingsProvider).weightUnit;
    final now = ref.watch(clockProvider)();
    final review = async.valueOrNull;

    return LargeTitlePage(
      showBack: true,
      eyebrow: review == null
          ? null
          : review.isComplete
              ? 'Resumen del año'
              : 'Del 1 de enero a hoy',
      title: 'Tu $year',
      actions: [
        if (years.length > 1)
          GlassIconButton(
            icon: Icons.calendar_month_rounded,
            label: 'Cambiar de año',
            onPressed: () => _pickYear(context, years),
          ),
        if (review != null && !review.isEmpty)
          GlassIconButton(
            icon: Icons.ios_share_rounded,
            label: 'Compartir',
            onPressed: () => showYearShareSheet(
              context,
              review: review,
              unit: unit,
              now: now,
            ),
          ),
      ],
      slivers: async.when(
        loading: () => const [
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  SizedBox(height: 8),
                  SkeletonCard(height: 170),
                  SizedBox(height: 10),
                  SkeletonCard(height: 220),
                ],
              ),
            ),
          ),
        ],
        error: (e, _) => [SliverToBoxAdapter(child: Text('Error: $e'))],
        data: (r) => r.isEmpty
            ? [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
                    child: Text(
                      'Todavía no hay entrenamientos en $year.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                ),
              ]
            : [
                for (final card in [
                  _HeroCard(review: r, unit: unit),
                  _ConsistencyCard(review: r, now: now),
                  _MonthsCard(review: r, now: now),
                  _ExercisesCard(review: r, unit: unit),
                  if (r.gains.isNotEmpty) _GainsCard(review: r, unit: unit),
                  if (r.muscleSets.isNotEmpty) _MusclesCard(review: r),
                  _RhythmCard(review: r),
                  if (r.bodyweight != null) _BodyweightCard(review: r, unit: unit),
                ])
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
                      child: card,
                    ),
                  ),
              ],
      ),
    );
  }

  void _pickYear(BuildContext context, List<int> years) {
    showActionSheet(
      context,
      title: 'Resumen del año',
      actions: [
        for (final y in years)
          SheetAction(
            label: '$y',
            icon: y == year ? Icons.check_rounded : null,
            onSelected: () => context.replace(AppRoutes.yearReview(y)),
          ),
      ],
    );
  }
}

/// "1.234": separador de miles español.
String thousands(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Horas enteras a partir de una hora; si no, minutos.
String hoursLabel(Duration d) =>
    d.inHours >= 1 ? '${d.inHours} h' : '${d.inMinutes} min';

String dayPartLabel(DayPart p) => switch (p) {
      DayPart.morning => 'Por la mañana',
      DayPart.afternoon => 'Por la tarde',
      DayPart.evening => 'Por la noche',
    };

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.review, required this.unit});

  final YearReview review;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = review;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(thousands(r.workouts), style: text.displayLarge?.copyWith(height: 1)),
          const SizedBox(height: 2),
          Text(
            r.workouts == 1 ? 'entrenamiento' : 'entrenamientos',
            style: text.titleMedium?.copyWith(color: AppColors.label2),
          ),
          const SizedBox(height: 18),
          StatRow(
            stats: [
              StatItem('Tiempo', hoursLabel(r.timeTrained)),
              StatItem('Volumen', formatVolumeInUnit(r.volumeKg, unit)),
              StatItem('Récords', thousands(r.prs), color: AppColors.record),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${thousands(r.sets)} series y ${thousands(r.reps)} repeticiones de trabajo',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ConsistencyCard extends StatelessWidget {
  const _ConsistencyCard({required this.review, required this.now});

  final YearReview review;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = review;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            icon: Icons.local_fire_department_rounded,
            title: 'Constancia',
            color: AppColors.orange,
            trailing: r.bestStreak == 1
                ? 'Mejor racha: 1 semana'
                : 'Mejor racha: ${r.bestStreak} semanas',
          ),
          const SizedBox(height: 10),
          Text(
            '${r.activeWeeks} de ${r.elapsedWeeks} semanas con entreno',
            style: text.titleMedium,
          ),
          const SizedBox(height: 12),
          Semantics(
            label: 'Semanas del año: ${r.activeWeeks} con entreno de ${r.elapsedWeeks}',
            excludeSemantics: true,
            child: _WeekGrid(review: r, now: now),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _Legend(color: AppColors.orange, label: 'Entrenada'),
              _Legend(color: AppColors.orange.withValues(alpha: 0.45), label: 'Recuperada'),
              _Legend(color: AppColors.blue.withValues(alpha: 0.6), label: 'Descanso'),
            ],
          ),
        ],
      ),
    );
  }
}

class _WeekGrid extends StatelessWidget {
  const _WeekGrid({required this.review, required this.now});

  final YearReview review;
  final DateTime now;

  static const _perRow = 13;
  static const _gap = 5.0;

  Color _color(WeekRecord w) {
    if (review.isFutureWeek(w, now)) return AppColors.fill4;
    return switch (w.status) {
      WeekStatus.trained => AppColors.orange,
      WeekStatus.repaired => AppColors.orange.withValues(alpha: 0.45),
      WeekStatus.rest => AppColors.blue.withValues(alpha: 0.6),
      WeekStatus.inProgress => AppColors.fill2,
      WeekStatus.recoverable || WeekStatus.missed => AppColors.fill3,
    };
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = (constraints.maxWidth - _gap * (_perRow - 1)) / _perRow;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final w in review.weeks)
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: _color(w),
                  borderRadius: BorderRadius.circular(size * 0.28),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _MonthsCard extends StatelessWidget {
  const _MonthsCard({required this.review, required this.now});

  final YearReview review;
  final DateTime now;

  static const _initials = ['E', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = review;
    final values = r.workoutsByMonth;
    final max = values.reduce((a, b) => a > b ? a : b);
    final best = r.bestMonth;
    final accent = Theme.of(context).colorScheme.primary;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(
            icon: Icons.bar_chart_rounded,
            title: 'Por meses',
            color: AppColors.green,
          ),
          const SizedBox(height: 14),
          Semantics(
            label: [
              for (var m = 0; m < 12; m++)
                if (values[m] > 0) '${monthName(m + 1)}: ${values[m]}',
            ].join(', '),
            excludeSemantics: true,
            child: SizedBox(
              height: 118,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var m = 0; m < 12; m++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (values[m] > 0)
                              Text('${values[m]}', style: text.labelSmall?.tabular),
                            const SizedBox(height: 3),
                            Container(
                              height: max == 0 ? 0 : 4 + 72 * values[m] / max,
                              decoration: BoxDecoration(
                                color: m + 1 == best ? accent : AppColors.fill1,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _initials[m],
                              style: text.labelSmall?.copyWith(
                                color: !r.isComplete && m + 1 > now.month
                                    ? AppColors.label4
                                    : AppColors.label2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (best != null) ...[
            const SizedBox(height: 10),
            Text(
              'Tu mejor mes: ${monthName(best)}, con ${values[best - 1]} '
              '${values[best - 1] == 1 ? 'entrenamiento' : 'entrenamientos'}.',
              style: text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _ExercisesCard extends StatelessWidget {
  const _ExercisesCard({required this.review, required this.unit});

  final YearReview review;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = review.exercises.take(5).toList();
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(
            icon: Icons.fitness_center_rounded,
            title: 'Lo que más hiciste',
            color: AppColors.blue,
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < top.length; i++)
            Semantics(
              button: true,
              label: '${i + 1}. ${top[i].name}: ${top[i].sets} series en ${top[i].sessions} días. '
                  'Serie más pesada: ${formatWeight(top[i].bestWeightKg, unit)} por ${top[i].bestWeightReps}',
              excludeSemantics: true,
              onTap: () => context.push(AppRoutes.historyExercise(top[i].exerciseId)),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.push(AppRoutes.historyExercise(top[i].exerciseId)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text('${i + 1}', style: text.titleMedium?.tabular.copyWith(color: AppColors.label3)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(top[i].name, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(
                              '${top[i].sets} series · ${top[i].sessions} ${top[i].sessions == 1 ? 'día' : 'días'}',
                              style: text.labelMedium,
                            ),
                          ],
                        ),
                      ),
                      if (top[i].bestWeightKg > 0)
                        Text(
                          '${formatWeight(top[i].bestWeightKg, unit)} × ${top[i].bestWeightReps}',
                          style: text.bodyMedium?.tabular.copyWith(color: AppColors.label2),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GainsCard extends StatelessWidget {
  const _GainsCard({required this.review, required this.unit});

  final YearReview review;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = review.gains.take(3).toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(
            icon: Icons.trending_up_rounded,
            title: 'Donde más has mejorado',
            color: AppColors.green,
          ),
          const SizedBox(height: 6),
          for (final e in top)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.name, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(
                          '1RM est. ${formatWeight(e.firstE1rmKg, unit, includeUnit: false)} → '
                          '${formatWeight(e.bestE1rmKg, unit)}',
                          style: text.labelMedium,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '+${(e.gainRatio * 100).round()} %',
                    style: text.titleMedium?.tabular.copyWith(color: AppColors.green),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'Comparando tu primera sesión del año con la mejor.',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _MusclesCard extends StatelessWidget {
  const _MusclesCard({required this.review});

  final YearReview review;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = review.muscleSets.take(6).toList();
    final max = top.first.value;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(
            icon: Icons.accessibility_new_rounded,
            title: 'Músculos',
            color: AppColors.purple,
            trailing: 'Series de trabajo',
          ),
          const SizedBox(height: 10),
          for (final m in top)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 136,
                    child: Text(m.key.displayName, style: text.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) => Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: c.maxWidth * m.value / max,
                          height: 10,
                          decoration: BoxDecoration(
                            color: m.key.brandColor,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(
                      thousands(m.value),
                      textAlign: TextAlign.right,
                      style: text.bodyMedium?.tabular.copyWith(color: AppColors.label2),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RhythmCard extends StatelessWidget {
  const _RhythmCard({required this.review});

  final YearReview review;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = review;
    final rows = [
      (
        'Día favorito',
        r.favoriteWeekday == null
            ? '—'
            : capitalize(weekdayName(DateTime(2024, 1, r.favoriteWeekday!))),
      ),
      (
        'Sueles ir',
        r.favoriteDayPart == null
            ? '—'
            : dayPartLabel(r.favoriteDayPart!).toLowerCase(),
      ),
      ('Sesión media', durationLabel(r.averageSession)),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(
            icon: Icons.schedule_rounded,
            title: 'Tu ritmo',
            color: AppColors.teal,
          ),
          const SizedBox(height: 6),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label, style: text.bodyMedium?.copyWith(color: AppColors.label2)),
                  ),
                  Text(value, style: text.titleMedium),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BodyweightCard extends StatelessWidget {
  const _BodyweightCard({required this.review, required this.unit});

  final YearReview review;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final b = review.bodyweight!;
    final delta = b.lastKg - b.firstKg;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(
            icon: Icons.monitor_weight_rounded,
            title: 'Peso corporal',
            color: AppColors.purple,
          ),
          const SizedBox(height: 10),
          Text(
            '${formatWeight(b.firstKg, unit, includeUnit: false)} → ${formatWeight(b.lastKg, unit)}',
            style: text.headlineSmall?.tabular,
          ),
          const SizedBox(height: 2),
          Text(
            delta.abs() < 0.05
                ? 'Igual que en tu primer registro del año'
                : '${delta > 0 ? '+' : '−'}${formatWeight(delta.abs(), unit)} desde tu primer registro del año',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}
