import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/database/app_database.dart';
import '../../core/providers/clock_provider.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/services/settings_service.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/line_chart_card.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../history/providers/history_providers.dart';
import 'providers/profile_providers.dart';
import 'providers/year_review_providers.dart';
import 'widgets/activity_heatmap_card.dart';
import 'widgets/bodyweight_form_dialog.dart';
import 'widgets/muscle_donut_card.dart';
import 'widgets/muscle_volume_card.dart';
import 'widgets/streak_sheet.dart';
import 'widgets/weekly_volume_chart.dart';

Future<void> _addWeight(BuildContext context, WidgetRef ref) async {
  final result = await BodyweightFormDialog.show(context);
  if (result == null) return;
  await ref.read(profileRepositoryProvider).addEntry(
        weightKg: result.weightKg,
        measuredAt: result.measuredAt,
      );
}

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries =
        ref.watch(bodyweightEntriesProvider).valueOrNull ?? const [];
    final unit = ref.watch(settingsProvider).weightUnit;

    return LargeTitlePage(
      title: 'Tú',
      compactTitle: 'Tú',
      actions: [
        GlassIconButton(
          icon: Icons.favorite_rounded,
          label: 'Salud',
          onPressed: () => context.push(AppRoutes.health),
        ),
        GlassIconButton(
          icon: Icons.settings_rounded,
          label: 'Ajustes',
          onPressed: () => context.push('/profile/settings'),
        ),
      ],
      slivers: [
        const SliverToBoxAdapter(child: _BackupReminder()),
        SliverToBoxAdapter(child: _Highlights(entries: entries)),
        const SliverToBoxAdapter(child: _YearReviewEntry()),
        SliverToBoxAdapter(
          child: LineChartCard(
            title: 'Peso corporal',
            icon: Icons.monitor_weight_rounded,
            color: AppColors.purple,
            points: [
              for (final e in entries)
                ChartPoint(time: e.measuredAt, value: unit.fromKg(e.weightKg)),
            ],
            unit: ' ${unit.label}',
            daysWindow: 90,
            emptyMessage: 'Registra tu peso dos veces para ver la tendencia.',
          ),
        ),
        const SliverToBoxAdapter(child: WeeklyVolumeChart()),
        const SliverToBoxAdapter(child: ActivityHeatmapCard()),
        const SliverToBoxAdapter(child: MuscleVolumeCard()),
        const SliverToBoxAdapter(child: MuscleDonutCard()),
        SliverToBoxAdapter(child: _WeightLog(entries: entries)),
      ],
    );
  }
}

/// Resumen de 2×2 tarjetas (como "Destacados" en Salud).
class _Highlights extends ConsumerWidget {
  const _Highlights({required this.entries});

  final List<BodyweightEntryRow> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final unit = ref.watch(settingsProvider).weightUnit;
    final stats = ref.watch(historyStatsProvider).valueOrNull;
    final latest = entries.isEmpty ? null : entries.first;
    final previous = entries.length > 1 ? entries[1] : null;
    final streak = streakTileText(ref.watch(streakSummaryProvider).valueOrNull);

    String weightCaption() {
      if (latest == null) return 'Sin registros';
      if (previous == null) return relativeDay(latest.measuredAt, now);
      final d = latest.weightKg - previous.weightKg;
      if (d.abs() < 0.05) return 'Igual que el anterior';
      return '${d > 0 ? '+' : '−'}${formatWeight(d.abs(), unit)} vs. anterior';
    }

    final volume = stats == null
        ? ('—', '')
        : _split(formatVolumeInUnit(stats.totalVolumeKg, unit));

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _HighlightTile(
                  icon: Icons.monitor_weight_rounded,
                  title: 'Peso',
                  color: AppColors.purple,
                  value: latest == null
                      ? '—'
                      : formatWeight(latest.weightKg, unit, includeUnit: false),
                  unit: latest == null ? null : unit.label,
                  caption: weightCaption(),
                  onTap: () => _addWeight(context, ref),
                  trailingIcon: Icons.add_rounded,
                  semantic: 'Registrar peso',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HighlightTile(
                  icon: Icons.local_fire_department_rounded,
                  title: streak.title,
                  color: AppColors.orange,
                  value: streak.value,
                  unit: streak.unit,
                  caption: streak.caption,
                  onTap: () => showStreakSheet(context),
                  trailingIcon: Icons.chevron_right_rounded,
                  semantic: 'Ver racha semanal',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _HighlightTile(
                  icon: Icons.fitness_center_rounded,
                  title: 'Entrenos',
                  color: AppColors.green,
                  value: '${stats?.totalSessions ?? 0}',
                  caption: '${stats?.sessionsThisMonth ?? 0} este mes',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HighlightTile(
                  icon: Icons.stacked_bar_chart_rounded,
                  title: 'Volumen',
                  color: AppColors.blue,
                  value: volume.$1,
                  unit: volume.$2,
                  caption: '${stats?.totalSets ?? 0} series en total',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static (String, String) _split(String formatted) {
    final i = formatted.lastIndexOf(' ');
    if (i < 0) return (formatted, '');
    return (formatted.substring(0, i), formatted.substring(i + 1));
  }
}

class _HighlightTile extends StatelessWidget {
  const _HighlightTile({
    required this.icon,
    required this.title,
    required this.color,
    required this.value,
    required this.caption,
    this.unit,
    this.onTap,
    this.trailingIcon,
    this.semantic,
  });

  final IconData icon;
  final String title;
  final Color color;
  final String value;
  final String? unit;
  final String caption;
  final VoidCallback? onTap;
  final IconData? trailingIcon;
  final String? semantic;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
      onTap: onTap,
      semanticLabel: semantic,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(title, style: text.titleSmall?.copyWith(color: color)),
              ),
              if (trailingIcon != null)
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.fill3,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(trailingIcon, size: 17, color: AppColors.label),
                ),
            ],
          ),
          const SizedBox(height: 14),
          MetricText(value: value, unit: unit, size: MetricSize.medium),
          const SizedBox(height: 2),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelMedium,
          ),
        ],
      ),
    );
  }
}

/// Últimos registros de peso; deslizar para borrar, tocar para editar.
class _WeightLog extends ConsumerWidget {
  const _WeightLog({required this.entries});

  final List<BodyweightEntryRow> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider).weightUnit;
    final now = ref.watch(clockProvider)();
    final text = Theme.of(context).textTheme;
    final shown = entries.take(8).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Registros de peso',
          actionLabel: 'Añadir',
          onAction: () => _addWeight(context, ref),
        ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
            child: AppCard(
              child: Text('Aún no has registrado tu peso.',
                  style: text.bodySmall),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.card),
              child: ColoredBox(
                color: AppColors.surface1,
                child: Column(
                  children: [
                    for (var i = 0; i < shown.length; i++) ...[
                      if (i > 0)
                        const Padding(
                          padding: EdgeInsets.only(left: 16),
                          child: Divider(),
                        ),
                      _WeightRow(entry: shown[i], unit: unit, now: now),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _WeightRow extends ConsumerWidget {
  const _WeightRow({required this.entry, required this.unit, required this.now});

  final BodyweightEntryRow entry;
  final WeightUnit unit;
  final DateTime now;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final result = await BodyweightFormDialog.show(
      context,
      initialWeightKg: entry.weightKg,
      initialMeasuredAt: entry.measuredAt,
      isEditing: true,
    );
    if (result == null) return;
    await ref.read(profileRepositoryProvider).updateEntry(
          id: entry.id,
          weightKg: result.weightKg,
          measuredAt: result.measuredAt,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppColors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      onDismissed: (_) =>
          ref.read(profileRepositoryProvider).deleteEntry(entry.id),
      child: InkWell(
        onTap: () => _edit(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  formatWeight(entry.weightKg, unit),
                  style: text.bodyLarge?.tabular,
                ),
              ),
              Text(relativeDay(entry.measuredAt, now), style: text.bodyMedium?.copyWith(color: AppColors.label2)),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded,
                  size: 20, color: AppColors.label3),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aviso para guardar una copia: los datos solo viven en este iPhone.
/// Entrada al resumen del año («Tu 2026»); en enero, el que acaba de
/// terminar.
class _YearReviewEntry extends ConsumerWidget {
  const _YearReviewEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final year = defaultReviewYear(ref.watch(clockProvider)());
    final review = ref.watch(yearReviewProvider(year)).valueOrNull;
    if (review == null || review.isEmpty) return const SizedBox.shrink();
    final unit = ref.watch(settingsProvider).weightUnit;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 10, AppSpace.page, 0),
      child: AppCard(
        onTap: () => context.push(AppRoutes.yearReview(year)),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.orange.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.calendar_month_rounded, color: AppColors.orange),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tu $year', style: text.titleMedium),
                  Text(
                    '${review.workouts} entrenos · '
                    '${formatVolumeInUnit(review.volumeKg, unit)} · '
                    '${review.prs} ${review.prs == 1 ? 'récord' : 'récords'}',
                    style: text.labelMedium,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.label3),
          ],
        ),
      ),
    );
  }
}

class _BackupReminder extends ConsumerWidget {
  const _BackupReminder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(settingsProvider.select((s) => s.lastBackupAt));
    final sessions = ref.watch(historyStatsProvider).valueOrNull?.totalSessions ?? 0;
    final now = ref.watch(clockProvider)();
    final stale = last == null || now.difference(last).inDays >= 14;
    if (!stale || sessions < 3) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 2),
      child: AppCard(
        onTap: () => context.push('/profile/settings'),
        semanticLabel: 'Hacer copia de seguridad',
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.cloud_upload_rounded, color: AppColors.blue, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Haz una copia de seguridad', style: text.titleSmall),
                  Text(
                    last == null
                        ? 'Tus $sessions entrenamientos solo están en este dispositivo.'
                        : 'La última copia es de hace ${now.difference(last).inDays} días.',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.label3),
          ],
        ),
      ),
    );
  }
}
