import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/formatters.dart';
import 'settings_providers.dart';

/// Semanas declaradas de descanso (descarga, viaje, enfermedad): no rompen
/// la racha. Se guardan como lunes "aaaa-mm-dd" en la pref
/// [RestWeeksNotifier.prefsKey] (viaja en las copias de seguridad).
class RestWeeksNotifier extends StateNotifier<Set<DateTime>> {
  RestWeeksNotifier(this._prefs) : super(_load(_prefs));

  static const prefsKey = 'training.restWeeks';

  final SharedPreferences _prefs;

  static Set<DateTime> _load(SharedPreferences prefs) {
    final raw = prefs.getStringList(prefsKey) ?? const <String>[];
    return {
      for (final s in raw)
        if (DateTime.tryParse(s) case final d?) startOfWeek(d),
    };
  }

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  bool isRest(DateTime anyDayOfWeek) => state.contains(startOfWeek(anyDayOfWeek));

  /// Marca o desmarca como descanso la semana que contiene [anyDayOfWeek].
  Future<void> toggle(DateTime anyDayOfWeek) async {
    final week = startOfWeek(anyDayOfWeek);
    final next = {...state};
    if (!next.remove(week)) next.add(week);
    state = next;
    await _prefs.setStringList(
      prefsKey,
      [for (final d in next) _key(d)]..sort(),
    );
  }
}

final restWeeksProvider =
    StateNotifierProvider<RestWeeksNotifier, Set<DateTime>>((ref) {
  // Se recarga al restaurar una copia o borrar todos los datos.
  ref.watch(preferencesRevisionProvider);
  return RestWeeksNotifier(ref.watch(sharedPreferencesProvider));
});
