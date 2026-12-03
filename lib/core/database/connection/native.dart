import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

import 'storage_report.dart';

QueryExecutor connect() {
  return LazyDatabase(() async {
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'gym_tracker.sqlite'));
    StorageReport.record(
      StorageReport(
        implementation: 'native',
        isVolatile: false,
        persistence: Future<bool?>.value(true),
      ),
    );
    return NativeDatabase.createInBackground(file);
  });
}

/// En apps nativas el archivo de la base de datos no lo desaloja nadie.
Future<bool?> queryPersistedStorage() async => true;
