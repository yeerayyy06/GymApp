import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/pr.dart';
import '../providers/history_providers.dart';

/// Tipo de récord tal y como se muestra en la interfaz.
enum PrLabel { weight, oneRm }

/// Series que batieron un récord en su momento (id de serie → tipos),
/// calculado con las reglas de `computePrEvents`.
final prLabelsProvider = Provider<Map<String, Set<PrLabel>>>((ref) {
  final events = ref.watch(prEventsProvider).valueOrNull ?? const {};
  return {
    for (final e in events.entries)
      e.key: {
        for (final k in e.value) k == PrKind.weight ? PrLabel.weight : PrLabel.oneRm,
      },
  };
});
