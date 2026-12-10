import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_providers.dart';

/// Notas fijadas por ejercicio (ajustes de la máquina, agarre, técnica): se
/// ven cada vez que se hace el ejercicio. Una pref por ejercicio,
/// `training.exerciseNote.<exerciseId>`, que viaja en las copias de
/// seguridad.
class ExerciseNotesNotifier extends StateNotifier<Map<String, String>> {
  ExerciseNotesNotifier(this._prefs) : super(_load(_prefs));

  static const prefix = 'training.exerciseNote.';
  static const maxLength = 280;

  final SharedPreferences _prefs;

  static Map<String, String> _load(SharedPreferences prefs) {
    return {
      for (final key in prefs.getKeys())
        if (key.startsWith(prefix))
          if (prefs.getString(key)?.trim() case final note?
              when note.isNotEmpty)
            key.substring(prefix.length): note,
    };
  }

  /// Guarda la nota del ejercicio; vacía (o null) la borra.
  Future<void> setNote(String exerciseId, String? text) async {
    var value = text?.trim() ?? '';
    if (value.length > maxLength) value = value.substring(0, maxLength);
    final next = {...state};
    if (value.isEmpty) {
      next.remove(exerciseId);
      state = next;
      await _prefs.remove('$prefix$exerciseId');
    } else {
      next[exerciseId] = value;
      state = next;
      await _prefs.setString('$prefix$exerciseId', value);
    }
  }
}

final exerciseNotesProvider =
    StateNotifierProvider<ExerciseNotesNotifier, Map<String, String>>((ref) {
  // Se recarga al restaurar una copia o borrar todos los datos.
  ref.watch(preferencesRevisionProvider);
  return ExerciseNotesNotifier(ref.watch(sharedPreferencesProvider));
});
