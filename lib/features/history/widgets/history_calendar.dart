import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/widgets/app_card.dart';
import '../providers/history_providers.dart';

/// Calendario mensual compacto: los días entrenados van rellenos y al
/// tocar uno se filtra la lista.
class HistoryCalendar extends ConsumerStatefulWidget {
  const HistoryCalendar({super.key});

  @override
  ConsumerState<HistoryCalendar> createState() => _HistoryCalendarState();
}

class _HistoryCalendarState extends ConsumerState<HistoryCalendar> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _month = DateTime(now.year, now.month);
  }

  void _shift(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  void _toggle(DateTime day) {
    final current = ref.read(selectedDayProvider);
    ref.read(selectedDayProvider.notifier).state = current == day ? null : day;
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final trained =
        ref.watch(workoutDaysProvider).valueOrNull ?? const <DateTime>{};
    final selected = ref.watch(selectedDayProvider);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = _month.weekday - 1;
    final cells = ((leading + daysInMonth) / 7).ceil() * 7;
    final trainedThisMonth = trained
        .where((d) => d.year == _month.year && d.month == _month.month)
        .length;
    final isCurrentMonth =
        _month.year == today.year && _month.month == today.month;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 0),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(monthYear(_month), style: text.titleMedium),
                      Text(
                        trainedThisMonth == 0
                            ? 'Sin entrenamientos'
                            : '$trainedThisMonth ${trainedThisMonth == 1 ? 'día entrenado' : 'días entrenados'}',
                        style: text.labelMedium,
                      ),
                    ],
                  ),
                ),
                _ArrowButton(
                  icon: Icons.chevron_left_rounded,
                  label: 'Mes anterior',
                  onTap: () => _shift(-1),
                ),
                const SizedBox(width: 6),
                _ArrowButton(
                  icon: Icons.chevron_right_rounded,
                  label: 'Mes siguiente',
                  onTap: isCurrentMonth ? null : () => _shift(1),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final l in weekdayInitials)
                  Expanded(
                    child: Center(
                      child: Text(l,
                          style: text.labelSmall
                              ?.copyWith(color: AppColors.label3)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (var row = 0; row < cells ~/ 7; row++)
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: Builder(builder: (context) {
                        final dayNum = row * 7 + col - leading + 1;
                        if (dayNum < 1 || dayNum > daysInMonth) {
                          return const SizedBox(height: 40);
                        }
                        final day =
                            DateTime(_month.year, _month.month, dayNum);
                        return _DayCell(
                          day: dayNum,
                          trained: trained.contains(day),
                          isToday: day == today,
                          isFuture: day.isAfter(today),
                          isSelected: selected == day,
                          accent: scheme.primary,
                          onAccent: scheme.onPrimary,
                          onTap: () => _toggle(day),
                        );
                      }),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: AppColors.fill4,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 22,
            color: onTap == null ? AppColors.label4 : AppColors.label,
          ),
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.trained,
    required this.isToday,
    required this.isFuture,
    required this.isSelected,
    required this.accent,
    required this.onAccent,
    required this.onTap,
  });

  final int day;
  final bool trained;
  final bool isToday;
  final bool isFuture;
  final bool isSelected;
  final Color accent;
  final Color onAccent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final Color fg = trained
        ? onAccent
        : isFuture
            ? AppColors.label3
            : AppColors.label;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '$day${trained ? ', entrenado' : ''}',
      excludeSemantics: true,
      onTap: isFuture ? null : onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isFuture ? null : onTap,
        child: SizedBox(
          height: 40,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: trained ? accent : null,
                border: isSelected
                    ? Border.all(color: AppColors.yellow, width: 2)
                    : isToday && !trained
                        ? Border.all(color: AppColors.label2, width: 1.2)
                        : null,
              ),
              alignment: Alignment.center,
              child: Text(
                '$day',
                style: text.bodyMedium?.tabular.copyWith(
                  color: fg,
                  fontWeight:
                      trained || isToday ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
