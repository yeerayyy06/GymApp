import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/year_review.dart';
import '../../../core/providers/clock_provider.dart';
import '../../../core/providers/rest_weeks_provider.dart';
import '../../history/providers/history_providers.dart';
import 'profile_providers.dart';

/// Series de trabajo de sesiones terminadas, con sus récords.
final reviewSetsProvider = StreamProvider<List<ReviewSet>>((ref) {
  return ref.watch(historyRepositoryProvider).watchReviewSets();
});

/// Años con algún entrenamiento, del más reciente al más antiguo.
final reviewYearsProvider = Provider<List<int>>((ref) {
  final sets = ref.watch(reviewSetsProvider).valueOrNull ?? const [];
  return reviewYears(sets);
});

/// El año que se resume por defecto: el actual; en enero, el que acaba de
/// terminar.
int defaultReviewYear(DateTime now) =>
    now.month == 1 ? now.year - 1 : now.year;

/// Resumen de un año (del 1 de enero a hoy si aún no ha terminado).
final yearReviewProvider =
    Provider.family<AsyncValue<YearReview>, int>((ref, year) {
  final sets = ref.watch(reviewSetsProvider);
  final weights = ref.watch(bodyweightEntriesProvider).valueOrNull ?? const [];
  final restWeeks = ref.watch(restWeeksProvider);
  final now = ref.watch(clockProvider)();
  return sets.whenData(
    (s) => computeYearReview(
      year: year,
      now: now,
      sets: s,
      bodyweight: [for (final w in weights) (at: w.measuredAt, kg: w.weightKg)],
      restWeeks: restWeeks,
    ),
  );
});
