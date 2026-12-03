import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:gym_tracker/core/database/app_database.dart';

/// Base de datos SQLite en memoria (usa la libsqlite3 del sistema).
AppDatabase newTestDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase.forTesting(NativeDatabase.memory());
}

/// Reloj controlable para los repositorios (`Clock`).
class TestClock {
  TestClock(this.now);

  DateTime now;

  DateTime call() => now;

  void set(DateTime value) => now = value;

  void advance(Duration d) => now = now.add(d);
}

/// Ids deterministas y ordenables: id-0000, id-0001, …
class SequentialIds {
  SequentialIds([this.prefix = 'id']);

  final String prefix;
  int _next = 0;

  String call() => '$prefix-${(_next++).toString().padLeft(4, '0')}';
}
