import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/connection/connection.dart' as connection;
import '../database/connection/storage_report.dart';
import '../services/backup_service.dart';
import 'clock_provider.dart';
import 'database_provider.dart';
import 'settings_providers.dart';

/// Copia de seguridad (exportar / restaurar JSON) y borrado total.
///
/// Tras `importJson` o `clearAllData` el servicio incrementa
/// [preferencesRevisionProvider], así que `settingsProvider` y
/// `healthProvider` se recargan solos; las pantallas basadas en streams de
/// Drift se actualizan solas también.
final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    db: ref.watch(databaseProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    clock: ref.watch(clockProvider),
    onPreferencesReplaced: () =>
        ref.read(preferencesRevisionProvider.notifier).state++,
  );
});

/// Dónde se guardan los datos y si corren peligro.
class StorageStatus {
  const StorageStatus({
    required this.implementation,
    required this.isVolatile,
    this.isPersisted,
    this.missingFeatures = const <String>[],
  });

  /// Implementación elegida: en web el nombre de `WasmStorageImplementation`
  /// (`opfsShared`, `opfsLocks`, `sharedIndexedDb`, `unsafeIndexedDb`,
  /// `inMemory`); `native` en apps nativas y tests.
  final String implementation;

  /// true si la base de datos está SOLO en memoria (el navegador no ofrece
  /// OPFS ni IndexedDB): todo se pierde al recargar. Nunca en nativo/tests.
  final bool isVolatile;

  /// ¿El navegador ha concedido almacenamiento persistente
  /// (`navigator.storage.persist()`)? false = puede borrarlo si le falta
  /// espacio o tras días sin uso; null = desconocido o no aplica.
  final bool? isPersisted;

  /// Funciones del navegador que faltan (diagnóstico).
  final List<String> missingFeatures;

  /// Hay riesgo real de perder datos: conviene insistir en exportar copias.
  bool get isAtRisk => isVolatile || isPersisted == false;

  /// Nombre legible de [implementation].
  String get implementationLabel => switch (implementation) {
        'opfsShared' || 'opfsLocks' => 'Archivos del navegador (OPFS)',
        'sharedIndexedDb' => 'IndexedDB',
        'unsafeIndexedDb' => 'IndexedDB (sin coordinación entre pestañas)',
        'inMemory' => 'Solo memoria (se borra al recargar)',
        'native' => 'Archivo local',
        _ => implementation,
      };

  @override
  String toString() => 'StorageStatus($implementation, '
      'isVolatile: $isVolatile, isPersisted: $isPersisted, '
      'missingFeatures: $missingFeatures)';
}

/// Estado del almacenamiento. Abre la base de datos si aún no lo estaba y
/// espera (máx. 3 s) a la respuesta de `navigator.storage.persist()`.
final storageStatusProvider = FutureProvider<StorageStatus>((ref) async {
  final db = ref.watch(databaseProvider);
  // La conexión es perezosa: la primera consulta es la que la abre y deja
  // el informe en StorageReport.current.
  await db.customSelect('SELECT 1').get();
  final report = StorageReport.current;
  if (report == null) {
    // Conexión propia (AppDatabase.forTesting, etc.): no es la de la app.
    return const StorageStatus(implementation: 'native', isVolatile: false);
  }
  bool? persisted;
  try {
    persisted = await (report.persistence ?? Future<bool?>.value())
        .timeout(const Duration(seconds: 3));
  } on TimeoutException {
    persisted = await connection.queryPersistedStorage();
  } catch (_) {
    persisted = null;
  }
  return StorageStatus(
    implementation: report.implementation,
    isVolatile: report.isVolatile,
    isPersisted: report.isVolatile ? false : persisted,
    missingFeatures: report.missingFeatures,
  );
});

/// true si quedan datos de prueba generados (y no borrados). Reactivo: se
/// actualiza al generar, quitar, restaurar o borrar datos.
final hasDemoDataProvider = StreamProvider<bool>((ref) {
  return ref.watch(demoDataServiceProvider).watchHasDemoData();
});
