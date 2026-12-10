import '../services/settings_service.dart';

const double _kgPerLb = 0.45359237;

extension WeightUnitFormat on WeightUnit {
  String get label => this == WeightUnit.kg ? 'kg' : 'lb';

  /// kg → valor en la unidad mostrada
  double fromKg(double kg) => this == WeightUnit.kg ? kg : kg / _kgPerLb;

  /// valor en la unidad mostrada → kg (para guardar en DB)
  double toKg(double value) => this == WeightUnit.kg ? value : value * _kgPerLb;
}

/// Formatea un peso (almacenado siempre en kg) en la unidad indicada,
/// con o sin sufijo " kg" / " lb". Un decimal, salvo cuartos de disco
/// (61,25 / 61,75), que se muestran enteros para no redondearlos al editar.
String formatWeight(
  double kg,
  WeightUnit unit, {
  bool includeUnit = true,
}) {
  final s = _number(unit.fromKg(kg));
  return includeUnit ? '$s ${unit.label}' : s;
}

String _number(double v) {
  final hundredths = (v * 100).round();
  if (hundredths % 25 == 0 && hundredths % 10 != 0) {
    return _es((hundredths / 100).toStringAsFixed(2));
  }
  final tenths = (v * 10).round();
  return tenths % 10 == 0
      ? '${tenths ~/ 10}'
      : _es((tenths / 10).toStringAsFixed(1));
}

/// Separador decimal español: "72,5".
String _es(String n) => n.replaceAll('.', ',');

/// Formatea un volumen acumulado (kg·rep). Cuando supera el umbral
/// salta a toneladas / kilolibras.
String formatVolumeInUnit(double kg, WeightUnit unit) {
  final v = unit.fromKg(kg);
  if (unit == WeightUnit.kg) {
    if (v >= 1000) return '${_es((v / 1000).toStringAsFixed(1))} t';
    return '${v.toStringAsFixed(0)} kg';
  } else {
    if (v >= 2000) return '${_es((v / 1000).toStringAsFixed(1))} klb';
    return '${v.toStringAsFixed(0)} lb';
  }
}
