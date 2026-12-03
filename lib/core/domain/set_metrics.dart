import '../database/app_database.dart';

/// Métricas derivadas de una serie registrada.
extension LoggedSetMetrics on LoggedSetRow {
  /// Volumen (kg × reps) que aporta la serie a los totales de la app
  /// (historial, estadísticas, sesión en vivo): solo cuentan las series
  /// completadas que no son de calentamiento.
  double get workingVolumeKg =>
      (isCompleted && !isWarmup) ? weightKg * reps : 0;
}
