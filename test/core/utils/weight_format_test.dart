import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/services/settings_service.dart';
import 'package:gym_tracker/core/utils/weight_format.dart';

void main() {
  test('kg: enteros sin decimales, un decimal o cuartos de disco', () {
    expect(formatWeight(60, WeightUnit.kg), '60 kg');
    expect(formatWeight(62.5, WeightUnit.kg), '62,5 kg');
    expect(formatWeight(61.25, WeightUnit.kg), '61,25 kg');
    expect(formatWeight(61.75, WeightUnit.kg, includeUnit: false), '61,75');
    expect(formatWeight(78.3333, WeightUnit.kg), '78,3 kg');
    expect(formatWeight(61.96, WeightUnit.kg), '62 kg');
    expect(formatWeight(0, WeightUnit.kg), '0 kg');
  });

  test('lb: lo escrito en libras vuelve redondo', () {
    final kg = WeightUnit.lbs.toKg(135);
    expect(formatWeight(kg, WeightUnit.lbs), '135 lb');
    expect(formatWeight(kg + WeightUnit.lbs.toKg(5), WeightUnit.lbs), '140 lb');
    expect(formatWeight(100, WeightUnit.lbs), '220,5 lb');
  });
}
