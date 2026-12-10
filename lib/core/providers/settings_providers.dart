import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/csv_export_service.dart';
import '../services/demo_data_service.dart';
import '../services/settings_service.dart';
import 'clock_provider.dart';
import 'database_provider.dart';
import 'id_provider.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in main() before runApp.',
  );
});

/// Se incrementa cuando las preferencias cambian en bloque por debajo de los
/// notifiers (restaurar una copia, borrar todos los datos). [settingsProvider]
/// y `healthProvider` lo observan y se recargan desde SharedPreferences.
final preferencesRevisionProvider = StateProvider<int>((ref) => 0);

final settingsServiceProvider = Provider<SettingsService>((ref) {
  return SettingsService(ref.watch(sharedPreferencesProvider));
});

class SettingsNotifier extends StateNotifier<SettingsState> {
  SettingsNotifier(this._service, {Clock? clock})
      : _clock = clock ?? DateTime.now,
        super(_service.load());

  final SettingsService _service;
  final Clock _clock;

  Future<void> setDefaultRestSeconds(int seconds) async {
    state = state.copyWith(defaultRestSeconds: seconds);
    await _service.saveDefaultRestSeconds(seconds);
  }

  Future<void> setExerciseRestSeconds(
    String exerciseId,
    int? seconds,
  ) async {
    final map = Map<String, int>.from(state.exerciseRestSeconds);
    if (seconds == null) {
      map.remove(exerciseId);
    } else {
      map[exerciseId] = seconds;
    }
    state = state.copyWith(exerciseRestSeconds: map);
    await _service.saveExerciseRestSeconds(exerciseId, seconds);
  }

  /// Fija (o con null quita) el salto de peso de un ejercicio, en kg.
  Future<void> setExerciseIncrementKg(String exerciseId, double? kg) async {
    final grams = kg == null ? null : (kg * 1000).round();
    final map = Map<String, int>.from(state.exerciseIncrementGrams);
    if (grams == null || grams <= 0) {
      map.remove(exerciseId);
    } else {
      map[exerciseId] = grams;
    }
    state = state.copyWith(exerciseIncrementGrams: map);
    await _service.saveExerciseIncrementGrams(
      exerciseId,
      grams == null || grams <= 0 ? null : grams,
    );
  }

  Future<void> setWeightUnit(WeightUnit unit) async {
    state = state.copyWith(weightUnit: unit);
    await _service.saveWeightUnit(unit);
  }

  Future<void> completeOnboarding() async {
    state = state.copyWith(hasCompletedOnboarding: true);
    await _service.saveOnboardingCompleted(true);
  }

  Future<void> setRestNotificationsEnabled(bool value) async {
    state = state.copyWith(restNotificationsEnabled: value);
    await _service.saveRestNotificationsEnabled(value);
  }

  Future<void> setAccentColor(AccentColor accent) async {
    state = state.copyWith(accentColor: accent);
    await _service.saveAccentColor(accent);
  }

  Future<void> setAppearanceMode(AppearanceMode mode) async {
    state = state.copyWith(appearanceMode: mode);
    await _service.saveAppearanceMode(mode);
  }

  Future<void> setReduceTransparency(bool value) async {
    state = state.copyWith(reduceTransparency: value);
    await _service.saveReduceTransparency(value);
  }

  Future<void> setIncreaseContrast(bool value) async {
    state = state.copyWith(increaseContrast: value);
    await _service.saveIncreaseContrast(value);
  }

  Future<void> setScreenAwake(ScreenAwakeMode mode) async {
    state = state.copyWith(screenAwake: mode);
    await _service.saveScreenAwake(mode);
  }

  /// Registra que se acaba de exportar (y guardar) una copia de seguridad:
  /// actualiza [SettingsState.lastBackupAt] y la pref `backup.lastExportAt`.
  /// Llamar DESPUÉS de que `saveTextFile` haya terminado bien.
  Future<void> recordBackupExported([DateTime? at]) async {
    final when = at ?? _clock();
    state = state.copyWith(lastBackupAt: when);
    await _service.saveLastBackupAt(when);
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, SettingsState>((ref) {
  ref.watch(preferencesRevisionProvider);
  return SettingsNotifier(
    ref.watch(settingsServiceProvider),
    clock: ref.watch(clockProvider),
  );
});

final demoDataServiceProvider = Provider<DemoDataService>((ref) {
  return DemoDataService(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

final csvExportServiceProvider = Provider<CsvExportService>((ref) {
  return CsvExportService(ref.watch(databaseProvider));
});
