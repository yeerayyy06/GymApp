import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/progress_finding.dart';
import '../../../core/providers/clock_provider.dart';
import '../../profile/providers/year_review_providers.dart';

/// Titular de Progreso: el ejercicio que más ha subido en las últimas
/// 12 semanas (null si no hay datos suficientes).
final progressFindingProvider = Provider<ProgressFinding?>((ref) {
  final sets = ref.watch(reviewSetsProvider).valueOrNull;
  if (sets == null) return null;
  return bestProgress(sets, ref.watch(clockProvider)());
});
