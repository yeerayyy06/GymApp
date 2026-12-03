/// Dónde guarda los datos la conexión real de la app (la que crea
/// `connect()`). Lo rellena la implementación de cada plataforma al abrir la
/// base de datos y lo lee `storageStatusProvider`.
class StorageReport {
  const StorageReport({
    required this.implementation,
    required this.isVolatile,
    this.missingFeatures = const <String>[],
    this.persistence,
  });

  /// Implementación de almacenamiento. En web es el nombre de
  /// `WasmStorageImplementation` elegido por drift (`opfsShared`,
  /// `opfsLocks`, `sharedIndexedDb`, `unsafeIndexedDb` o `inMemory`); en
  /// apps nativas, `native`.
  final String implementation;

  /// true si la base de datos vive solo en memoria: se perderá al recargar.
  final bool isVolatile;

  /// Funciones del navegador que faltan y han condicionado la elección
  /// (`MissingBrowserFeature.name`), ordenadas.
  final List<String> missingFeatures;

  /// Resultado de pedir almacenamiento persistente
  /// (`navigator.storage.persist()` en web): true concedido, false denegado,
  /// null desconocido / no soportado.
  final Future<bool?>? persistence;

  static StorageReport? _current;

  /// Informe de la última conexión abierta con `connect()`, o null si la app
  /// usa otra conexión (p. ej. `AppDatabase.forTesting`).
  static StorageReport? get current => _current;

  /// Lo llama la implementación de `connect()` de cada plataforma.
  static void record(StorageReport report) => _current = report;
}
