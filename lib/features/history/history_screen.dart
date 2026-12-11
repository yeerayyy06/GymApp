import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/utils/weight_format.dart';
import '../../shared/date_labels.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/line_chart_card.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/skeleton.dart';
import 'data/history_models.dart';
import 'providers/history_providers.dart';
import 'providers/progress_providers.dart';
import 'widgets/history_calendar.dart';
import 'widgets/history_search_delegate.dart';
import 'widgets/recent_prs_card.dart';
import 'widgets/session_card.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allAsync = ref.watch(sessionSummariesProvider);
    final filtered = ref.watch(filteredSessionSummariesProvider).valueOrNull;
    final selectedDay = ref.watch(selectedDayProvider);
    final total = allAsync.valueOrNull?.length ?? 0;
    final unit = ref.watch(settingsProvider).weightUnit;
    final found = ref.watch(progressFindingProvider);
    final fromR = found == null ? 0 : unit.fromKg(found.fromKg).round();
    final toR = found == null ? 0 : unit.fromKg(found.toKg).round();
    // Titular solo si la subida se ve en números redondos.
    final finding = toR > fromR ? found : null;
    const strong = TextStyle(fontWeight: FontWeight.w600, color: AppColors.label);

    return LargeTitlePage(
      title: finding == null
          ? 'Progreso'
          : '+${toR - fromR} ${unit.label} en ${decapitalize(finding.exerciseName)}',
      compactTitle: 'Progreso',
      eyebrow: finding != null
          ? 'Progreso de las últimas 12 semanas'
          : total == 0
          ? null
          : '$total ${total == 1 ? 'entrenamiento' : 'entrenamientos'}',
      lede: finding == null
          ? null
          : Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Tu 1RM estimado ha pasado de '),
                TextSpan(text: '$fromR', style: strong),
                const TextSpan(text: ' a '),
                TextSpan(text: '$toR ${unit.label}', style: strong),
                TextSpan(
                  text: finding.weeks == 1
                      ? ' en 1 semana.'
                      : ' en ${finding.weeks} semanas.',
                ),
              ]),
              style: AppText.lede,
            ),
      actions: [
        GlassIconButton(
          icon: Icons.search_rounded,
          label: 'Buscar',
          onPressed: () =>
              showSearch(context: context, delegate: HistorySearchDelegate()),
        ),
      ],
      slivers: allAsync.when(
        loading: () => const [
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  SizedBox(height: 8),
                  SkeletonCard(height: 300),
                  SizedBox(height: 16),
                  SkeletonCard(height: 160),
                  SizedBox(height: 10),
                  SkeletonCard(height: 160),
                ],
              ),
            ),
          ),
        ],
        error: (e, _) => [SliverToBoxAdapter(child: Text('Error: $e'))],
        data: (all) {
          if (all.isEmpty) {
            return const [
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyHistory(),
              ),
            ];
          }
          final list = filtered ?? all;
          return [
            if (finding != null && selectedDay == null)
              SliverToBoxAdapter(
                child: LineChartCard(
                  title: '1RM estimado de ${decapitalize(finding.exerciseName)}',
                  icon: Icons.show_chart_rounded,
                  color: AppColors.record,
                  points: [
                    for (final (day, kg) in finding.points)
                      ChartPoint(time: day, value: unit.fromKg(kg)),
                  ],
                  unit: ' ${unit.label}',
                  daysWindow: 84,
                  padding: const EdgeInsets.fromLTRB(
                      AppSpace.page, 16, AppSpace.page, 6),
                ),
              ),
            const SliverToBoxAdapter(child: HistoryCalendar()),
            if (selectedDay == null)
              const SliverToBoxAdapter(child: RecentPRsCard()),
            if (selectedDay != null)
              SliverToBoxAdapter(child: _DayFilter(day: selectedDay)),
            if (list.isEmpty)
              const SliverToBoxAdapter(child: _NoSessionsThatDay())
            else
              ..._monthSections(context, list),
          ];
        },
      ),
    );
  }

  List<Widget> _monthSections(BuildContext context, List<SessionSummary> list) {
    final text = Theme.of(context).textTheme;
    final groups = <DateTime, List<SessionSummary>>{};
    for (final s in list) {
      final d = s.session.startedAt;
      groups.putIfAbsent(DateTime(d.year, d.month), () => []).add(s);
    }
    final slivers = <Widget>[];
    for (final entry in groups.entries) {
      final n = entry.value.length;
      slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.page + 4, AppSpace.section, AppSpace.page + 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  monthYear(entry.key).toUpperCase(),
                  semanticsLabel: monthYear(entry.key),
                  style: AppText.section,
                ),
              ),
              Text(
                '$n ${n == 1 ? 'entreno' : 'entrenos'}',
                style: text.labelMedium,
              ),
            ],
          ),
        ),
      ));
      slivers.add(SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
        sliver: SliverList.separated(
          itemCount: n,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => SessionCard(summary: entry.value[i]),
        ),
      ));
    }
    return slivers;
  }
}

class _DayFilter extends ConsumerWidget {
  const _DayFilter({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 12, AppSpace.page, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              capitalize(longDate(day)),
              style: text.titleSmall,
            ),
          ),
          TextButton(
            onPressed: () => ref.read(selectedDayProvider.notifier).state = null,
            child: const Text('Ver todo'),
          ),
        ],
      ),
    );
  }
}

class _NoSessionsThatDay extends StatelessWidget {
  const _NoSessionsThatDay();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 0),
      child: Text(
        'No entrenaste este día.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.label2,
            ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 0, 40, 80),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history_rounded, size: 44, color: AppColors.label3),
          const SizedBox(height: 14),
          Text('Aún no hay entrenamientos', style: text.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Cuando termines uno aparecerá aquí, con su duración, volumen y récords.',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}
