import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/providers/settings_providers.dart';
import 'package:gym_tracker/core/services/settings_service.dart';
import 'package:gym_tracker/features/workout/providers/rest_timer_provider.dart';
import 'package:gym_tracker/features/workout/providers/workout_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('cuándo se mantiene la pantalla encendida según el ajuste', () {
    for (final (mode, resting, training, expected) in [
      (ScreenAwakeMode.off, true, true, false),
      (ScreenAwakeMode.rest, false, true, false),
      (ScreenAwakeMode.rest, true, true, true),
      (ScreenAwakeMode.workout, false, true, true),
      (ScreenAwakeMode.workout, false, false, false),
      (ScreenAwakeMode.workout, true, false, true),
    ]) {
      expect(
        mode.keepsScreenOn(resting: resting, training: training),
        expected,
        reason: '$mode resting=$resting training=$training',
      );
    }
  });

  test('el ajuste se guarda; por defecto, en el descanso', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(SettingsService(prefs).load().screenAwake, ScreenAwakeMode.rest);
    await SettingsService(prefs).saveScreenAwake(ScreenAwakeMode.workout);
    expect(prefs.getString('settings.screenAwake'), 'workout');
    expect(SettingsService(prefs).load().screenAwake, ScreenAwakeMode.workout);
    await prefs.setString('settings.screenAwake', 'raro');
    expect(SettingsService(prefs).load().screenAwake, ScreenAwakeMode.rest);
  });

  test('keepScreenOnProvider sigue al descanso y a la sesión activa', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final session = WorkoutSessionRow(
      id: 's',
      startedAt: DateTime(2026, 12, 10, 18),
      createdAt: DateTime(2026, 12, 10, 18),
      updatedAt: DateTime(2026, 12, 10, 18),
    );
    final active = StateProvider<WorkoutSessionRow?>((_) => null);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        activeSessionProvider.overrideWith(
          (ref) => Stream.value(ref.watch(active)),
        ),
      ],
    );
    addTearDown(container.dispose);
    final seen = <bool>[];
    container.listen<bool>(keepScreenOnProvider, (_, on) => seen.add(on),
        fireImmediately: true);
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    // Sin sesión ni descanso: apagada.
    expect(container.read(keepScreenOnProvider), isFalse);

    // Descanso en marcha: encendida; al saltarlo, apagada.
    container.read(restTimerProvider.notifier).start();
    expect(container.read(keepScreenOnProvider), isTrue);
    container.read(restTimerProvider.notifier).skip();
    expect(container.read(keepScreenOnProvider), isFalse);

    // «Todo el entreno»: encendida mientras haya sesión.
    await container
        .read(settingsProvider.notifier)
        .setScreenAwake(ScreenAwakeMode.workout);
    container.read(active.notifier).state = session;
    await settle();
    expect(container.read(keepScreenOnProvider), isTrue);
    container.read(active.notifier).state = null;
    await settle();
    expect(container.read(keepScreenOnProvider), isFalse);

    // «Nunca»: ni con descanso.
    await container
        .read(settingsProvider.notifier)
        .setScreenAwake(ScreenAwakeMode.off);
    container.read(restTimerProvider.notifier).start();
    expect(container.read(keepScreenOnProvider), isFalse);
    expect(seen, [false, true, false, true, false]);
  });
}
