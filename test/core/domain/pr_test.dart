import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/domain/pr.dart';

/// Constructor corto de series para las pruebas.
class _Log {
  final records = <PrSetRecord>[];
  var _n = 0;

  /// Añade una serie del ejercicio [ex] en la sesión [session] (que empieza
  /// el día [day] de diciembre de 2026). Devuelve su id.
  String add(
    String session,
    int day,
    double kg,
    int reps, {
    String ex = 'bench',
    int order = 0,
    int? setNumber,
    bool warmup = false,
    bool completed = true,
    bool deleted = false,
  }) {
    final id = 's${_n++}';
    final number = setNumber ??
        records
                .where((r) => r.sessionId == session && r.exerciseId == ex)
                .length +
            1;
    records.add(
      PrSetRecord(
        setId: id,
        exerciseId: ex,
        sessionId: session,
        sessionStartedAt: DateTime(2026, 12, day, 18),
        orderInSession: order,
        setNumber: number,
        weightKg: kg,
        reps: reps,
        isWarmup: warmup,
        isCompleted: completed,
        isDeleted: deleted,
      ),
    );
    return id;
  }
}

void main() {
  test('la primera sesión de un ejercicio no tiene récords (fija la base)', () {
    final log = _Log();
    log.add('A', 1, 60, 8);
    log.add('A', 1, 70, 5);
    log.add('A', 1, 80, 3);
    expect(computePrEvents(log.records), isEmpty);
  });

  test('solo la primera serie que supera la marca es récord (no las que empatan)',
      () {
    final log = _Log();
    log.add('A', 1, 95, 5);
    final first = log.add('B', 3, 100, 5);
    final tie1 = log.add('B', 3, 100, 5);
    final tie2 = log.add('B', 3, 100, 5);
    final prs = computePrEvents(log.records);
    expect(prs[first], {PrKind.weight, PrKind.oneRm});
    expect(prs.containsKey(tie1), isFalse);
    expect(prs.containsKey(tie2), isFalse);
    // Igualarlo en una sesión posterior tampoco es récord.
    final later = log.add('C', 5, 100, 5);
    expect(computePrEvents(log.records).containsKey(later), isFalse);
  });

  test('dentro de una sesión cada serie compite con las anteriores', () {
    final log = _Log();
    log.add('A', 1, 90, 5);
    final s1 = log.add('B', 2, 100, 5);
    final s2 = log.add('B', 2, 102.5, 5);
    final s3 = log.add('B', 2, 101, 5);
    final prs = computePrEvents(log.records);
    expect(prs[s1], contains(PrKind.weight));
    expect(prs[s2], contains(PrKind.weight));
    expect(prs.containsKey(s3), isFalse);
  });

  test('récord de 1RM independiente del de peso (Epley)', () {
    final log = _Log();
    log.add('A', 1, 100, 5); // 1RM ≈ 116.7
    final moreReps = log.add('B', 2, 95, 10); // 1RM ≈ 126.7, menos peso
    final heavier = log.add('C', 3, 105, 1); // 105 kg, 1RM 105
    final prs = computePrEvents(log.records);
    expect(prs[moreReps], {PrKind.oneRm});
    expect(prs[heavier], {PrKind.weight});
  });

  test('calentamientos, borradores y borradas no cuentan ni como base', () {
    final log = _Log();
    // La sesión A solo tiene calentamiento: no es la "primera sesión".
    log.add('A', 1, 200, 1, warmup: true);
    log.add('B', 2, 80, 5); // base real
    final pr = log.add('C', 3, 85, 5);
    final draft = log.add('C', 3, 150, 5, completed: false);
    final deleted = log.add('C', 3, 160, 5, deleted: true);
    final heavyWarmup = log.add('D', 4, 300, 1, warmup: true);
    final prs = computePrEvents(log.records);
    expect(prs.keys, [pr]);
    expect(prs.containsKey(draft), isFalse);
    expect(prs.containsKey(deleted), isFalse);
    expect(prs.containsKey(heavyWarmup), isFalse);
  });

  test('ordena por fecha de sesión, orden del ejercicio y nº de serie', () {
    final log = _Log();
    // Se añaden desordenadas a propósito.
    final b2 = log.add('B', 5, 105, 3, setNumber: 2);
    final b1 = log.add('B', 5, 102, 3, setNumber: 1);
    log.add('A', 1, 100, 3);
    // Mismo ejercicio dos veces en la sesión C: primero el orden 1, luego 0.
    final cLate = log.add('C', 9, 108, 3, order: 1, setNumber: 1);
    final cEarly = log.add('C', 9, 107, 3, order: 0, setNumber: 1);
    final prs = computePrEvents(log.records);
    expect(prs[b1], contains(PrKind.weight));
    expect(prs[b2], contains(PrKind.weight));
    expect(prs[cEarly], contains(PrKind.weight)); // 107 > 105
    expect(prs[cLate], contains(PrKind.weight)); // 108 > 107
  });

  test('cada ejercicio lleva su propia marca y su propia primera sesión', () {
    final log = _Log();
    log.add('A', 1, 100, 5, ex: 'bench');
    final squatFirst = log.add('B', 2, 140, 5, ex: 'squat');
    final benchPr = log.add('B', 2, 101, 5, ex: 'bench', order: 1);
    final squatPr = log.add('C', 3, 142.5, 5, ex: 'squat');
    final prs = computePrEvents(log.records);
    expect(prs.containsKey(squatFirst), isFalse); // 1ª sesión de sentadilla
    expect(prs[benchPr], contains(PrKind.weight));
    expect(prs[squatPr], contains(PrKind.weight));
  });

  test('margen de 0.001 kg', () {
    final log = _Log();
    log.add('A', 1, 100, 1);
    final almost = log.add('B', 2, 100.0005, 1);
    final real = log.add('C', 3, 100.01, 1);
    final prs = computePrEvents(log.records);
    expect(prs.containsKey(almost), isFalse);
    expect(prs[real], {PrKind.weight, PrKind.oneRm});
  });

  test('peso corporal a 0 kg nunca es récord de peso', () {
    final log = _Log();
    log.add('A', 1, 0, 8, ex: 'pullup');
    final more = log.add('B', 2, 0, 12, ex: 'pullup');
    expect(computePrEvents(log.records).containsKey(more), isFalse);
  });
}
