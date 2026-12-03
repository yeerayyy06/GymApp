import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:web/web.dart' as web;

import 'storage_report.dart';

QueryExecutor connect() {
  return LazyDatabase(() async {
    final result = await WasmDatabase.open(
      databaseName: 'gym_tracker',
      sqlite3Uri: Uri.parse('sqlite3.wasm'),
      driftWorkerUri: Uri.parse('drift_worker.js'),
    );
    final implementation = result.chosenImplementation;
    final isVolatile = implementation == WasmStorageImplementation.inMemory;
    StorageReport.record(
      StorageReport(
        implementation: implementation.name,
        isVolatile: isVolatile,
        missingFeatures: [
          for (final feature in result.missingFeatures) feature.name,
        ]..sort(),
        // Sin persistencia real no tiene sentido pedirla. Si no, se pide sin
        // esperar: Firefox puede mostrar un aviso y no debe bloquear la DB.
        persistence:
            isVolatile ? Future<bool?>.value(false) : _requestPersistence(),
      ),
    );
    return result.resolvedExecutor;
  });
}

/// Consulta (sin pedir nada) si el origen tiene almacenamiento persistente:
/// `navigator.storage.persisted()`. null si no está soportado.
Future<bool?> queryPersistedStorage() async {
  try {
    final storage = _storageManager();
    if (storage == null || !storage.has('persisted')) return null;
    return (await storage.persisted().toDart).toDart;
  } catch (_) {
    return null;
  }
}

/// Pide al navegador que no desaloje los datos del origen
/// (`navigator.storage.persist()`), salvo que ya los tenga protegidos.
Future<bool?> _requestPersistence() async {
  try {
    final storage = _storageManager();
    if (storage == null) return null;
    if (storage.has('persisted') && (await storage.persisted().toDart).toDart) {
      return true;
    }
    if (!storage.has('persist')) return null;
    return (await storage.persist().toDart).toDart;
  } catch (_) {
    return null;
  }
}

web.StorageManager? _storageManager() {
  final navigator = web.window.navigator;
  if (!navigator.has('storage')) return null;
  final storage = navigator.getProperty<JSAny?>('storage'.toJS);
  if (storage == null || storage.isUndefinedOrNull) return null;
  return navigator.storage;
}
