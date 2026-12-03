import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/providers/clock_provider.dart';
import 'package:gym_tracker/core/providers/data_providers.dart';
import 'package:gym_tracker/core/providers/database_provider.dart';
import 'package:gym_tracker/core/providers/id_provider.dart';
import 'package:gym_tracker/core/providers/settings_providers.dart';
import 'package:gym_tracker/core/services/settings_service.dart';
import 'package:gym_tracker/features/health/providers/health_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_env.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  late ProviderContainer container;
  final now = DateTime(2026, 12, 3, 18, 30);

  setUp(() async {
    db = newTestDatabase();
    SharedPreferences.setMockInitialValues({
      'settings.weightUnit': 'lbs',
      'health.water.2026-12-03': 4,
    });
    prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(() => now),
        idGeneratorProvider.overrideWithValue(SequentialIds().call),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('recordBackupExported actualiza lastBackupAt y la preferencia', () async {
    expect(container.read(settingsProvider).lastBackupAt, isNull);
    await container.read(settingsProvider.notifier).recordBackupExported();
    expect(container.read(settingsProvider).lastBackupAt, now);
    expect(prefs.getString(SettingsService.lastBackupKey),
        now.toUtc().toIso8601String());
    // Se lee de nuevo al recargar.
    expect(SettingsService(prefs).load().lastBackupAt, now);
  });

  test('restaurar recarga ajustes y Salud sin invalidar nada a mano', () async {
    final backup = container.read(backupServiceProvider);
    final json = await backup.exportJson();

    final settings = container.read(settingsProvider.notifier);
    await settings.setWeightUnit(WeightUnit.kg);
    await container.read(healthProvider.notifier).setWater(DateTime(2026, 12, 3), 9);
    expect(container.read(settingsProvider).weightUnit, WeightUnit.kg);
    expect(container.read(healthProvider).waterFor(DateTime(2026, 12, 3)), 9);

    await backup.importJson(json);
    expect(container.read(settingsProvider).weightUnit, WeightUnit.lbs);
    expect(container.read(healthProvider).waterFor(DateTime(2026, 12, 3)), 4);

    await backup.clearAllData();
    expect(container.read(healthProvider).waterFor(DateTime(2026, 12, 3)), 0);
    expect(container.read(settingsProvider).weightUnit, WeightUnit.lbs);
  });

  test('storageStatusProvider: la base de datos de tests no es volátil',
      () async {
    final status = await container.read(storageStatusProvider.future);
    expect(status.isVolatile, isFalse);
    expect(status.isAtRisk, isFalse);
    expect(status.implementation, 'native');
  });

  test('hasDemoDataProvider sigue a generar y quitar', () async {
    final sub = container.listen(hasDemoDataProvider, (_, __) {});
    expect(await container.read(hasDemoDataProvider.future), isFalse);
    await container.read(demoDataServiceProvider).generate(days: 14);
    await pumpEventQueue();
    expect(container.read(hasDemoDataProvider).value, isTrue);
    await container.read(demoDataServiceProvider).removeDemoData();
    await pumpEventQueue();
    expect(container.read(hasDemoDataProvider).value, isFalse);
    sub.close();
  });
}
