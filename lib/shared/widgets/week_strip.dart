import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../date_labels.dart';

/// Tira de lunes a domingo con los días entrenados rellenos.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.trainedWeekdays,
    required this.todayWeekday,
  });

  /// Días de la semana (1 = lunes) con al menos un entrenamiento.
  final Set<int> trainedWeekdays;
  final int todayWeekday;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        for (var day = 1; day <= 7; day++)
          Expanded(
            child: Column(
              children: [
                Text(
                  weekdayInitials[day - 1],
                  style: text.labelSmall?.copyWith(
                    color: day == todayWeekday
                        ? AppColors.label
                        : AppColors.label2,
                    fontWeight:
                        day == todayWeekday ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                _Dot(
                  trained: trainedWeekdays.contains(day),
                  today: day == todayWeekday,
                  future: day > todayWeekday,
                  accent: accent,
                  onAccent: onAccent,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.trained,
    required this.today,
    required this.future,
    required this.accent,
    required this.onAccent,
  });

  final bool trained;
  final bool today;
  final bool future;
  final Color accent;
  final Color onAccent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: trained
            ? accent
            : future
                ? AppColors.fill4.withValues(alpha: 0.12)
                : AppColors.fill4,
        border: today && !trained
            ? Border.all(color: AppColors.label2, width: 1.5)
            : null,
      ),
      child: trained
          ? Icon(Icons.check_rounded, size: 18, color: onAccent)
          : null,
    );
  }
}
