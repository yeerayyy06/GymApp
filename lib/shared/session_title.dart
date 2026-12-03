import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/app_database.dart';
import '../features/routines/providers/routine_providers.dart';

typedef _TitleKey = ({String? routineDayId, int hour});

/// Nombre a mostrar para una sesión: el de su rutina o, si no tiene,
/// uno según la hora del día (como hace Hevy).
final _sessionTitleProvider = Provider.family<String, _TitleKey>((ref, key) {
  if (key.routineDayId != null) {
    final routines = ref.watch(routinesProvider).valueOrNull;
    if (routines != null) {
      for (final r in routines) {
        if (r.dayId == key.routineDayId) return r.routine.name;
      }
    }
  }
  final h = key.hour;
  if (h >= 5 && h < 12) return 'Entreno de mañana';
  if (h >= 12 && h < 15) return 'Entreno de mediodía';
  if (h >= 15 && h < 21) return 'Entreno de tarde';
  return 'Entreno de noche';
});

String watchSessionTitle(WidgetRef ref, WorkoutSessionRow session) =>
    ref.watch(_sessionTitleProvider(
      (routineDayId: session.routineDayId, hour: session.startedAt.hour),
    ));
