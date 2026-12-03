import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/database/app_database.dart';
import 'package:gym_tracker/core/services/csv_export_service.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_env.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = newTestDatabase());
  tearDown(() => db.close());

  test('la exportación CSV solo incluye series completadas y vivas', () async {
    final fx = Fixtures(db, SequentialIds());
    final bench = await fx.exercise('Press de banca, "plano"');
    final session = await fx.session(DateTime(2026, 12, 2, 18), notes: 'a,b');
    final logged = await fx.logged(session, bench);
    await fx.set(logged, 1, 40, 10, warmup: true);
    await fx.set(logged, 2, 100, 5);
    await fx.set(logged, 3, 200, 5, completed: false); // borrador
    await fx.set(logged, 4, 300, 5, deleted: true);

    final csv = await CsvExportService(db).buildSessionsCsv();
    expect(csv.rowCount, 2);
    final lines = csv.csv.trim().split('\n');
    expect(lines, hasLength(3)); // cabecera + 2
    expect(lines.first, startsWith('session_id,session_started_at'));
    expect(csv.csv, contains(',100.0,5,'));
    expect(csv.csv, isNot(contains(',200.0,')));
    expect(csv.csv, isNot(contains(',300.0,')));
    // Escapado de comas y comillas.
    expect(csv.csv, contains('"Press de banca, ""plano"""'));
    expect(csv.csv, contains('"a,b"'));
  });
}
