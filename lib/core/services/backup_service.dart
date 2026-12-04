import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../domain/catalog_source.dart';
import '../domain/muscle_group.dart';
import '../providers/clock_provider.dart';

/// Error al leer una copia de seguridad. [message] está pensado para
/// mostrárselo al usuario tal cual; [details] es el detalle técnico.
///
/// Cuando se lanza, los datos actuales NO se han tocado.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message, {this.details});

  final String message;
  final String? details;

  @override
  String toString() => details == null
      ? 'BackupFormatException: $message'
      : 'BackupFormatException: $message ($details)';
}

/// Qué contiene (o contenía) una copia de seguridad.
class BackupSummary {
  const BackupSummary({
    required this.exportedAt,
    required this.exercises,
    required this.routines,
    required this.routineDays,
    required this.routineExercises,
    required this.sessions,
    required this.loggedExercises,
    required this.sets,
    required this.bodyweightEntries,
    required this.preferences,
  });

  /// Fecha de exportación indicada en el archivo (hora local), si la hay.
  final DateTime? exportedAt;
  final int exercises;
  final int routines;
  final int routineDays;
  final int routineExercises;
  final int sessions;
  final int loggedExercises;
  final int sets;
  final int bodyweightEntries;

  /// Preferencias (`settings.*`, `health.*`, `demo.*`) incluidas.
  final int preferences;

  int get totalRows =>
      exercises +
      routines +
      routineDays +
      routineExercises +
      sessions +
      loggedExercises +
      sets +
      bodyweightEntries;

  @override
  String toString() => 'BackupSummary(exportedAt: $exportedAt, '
      'exercises: $exercises, routines: $routines, '
      'routineDays: $routineDays, routineExercises: $routineExercises, '
      'sessions: $sessions, loggedExercises: $loggedExercises, sets: $sets, '
      'bodyweightEntries: $bodyweightEntries, preferences: $preferences)';
}

/// Copia de seguridad completa en JSON: todas las tablas + preferencias.
///
/// Formato (versión [formatVersion]):
/// ```json
/// {"format": "gym-tracker-backup", "version": 1,
///  "exportedAt": "2026-12-03T18:22:00.000Z",
///  "data": {"exercises": [...], "routines": [...], "routineDays": [...],
///           "routineExercises": [...], "workoutSessions": [...],
///           "loggedExercises": [...], "loggedSets": [...],
///           "bodyweightEntries": [...]},
///  "preferences": {"settings.weightUnit": "kg", "health.water.2026-12-03": 5}}
/// ```
/// - Cada fila usa los nombres de campo de Drift (camelCase); las fechas van
///   en ISO-8601 UTC y los grupos musculares/fuentes por nombre de enum.
/// - Se exportan las filas no borradas cuyo padre también se exporta
///   (incluido TODO el catálogo de ejercicios: sus ids son UUID aleatorios
///   de cada instalación). Excepción: si una fila exportada apunta a un
///   ejercicio, día o rutina borrados (p. ej. una sesión empezada desde una
///   rutina que luego se borró), ese padre viaja también, con su `deletedAt`,
///   para que la copia sea siempre restaurable.
/// - `preferences` lleva todas las claves `settings.*` y `health.*`, y
///   también `demo.*` (marca de datos de prueba). `backup.lastExportAt` no
///   viaja: es de este dispositivo.
class BackupService {
  BackupService({
    required AppDatabase db,
    required SharedPreferences prefs,
    required Clock clock,
    void Function()? onPreferencesReplaced,
  })  : _db = db,
        _prefs = prefs,
        _clock = clock,
        _onPreferencesReplaced = onPreferencesReplaced;

  final AppDatabase _db;
  final SharedPreferences _prefs;
  final Clock _clock;
  final void Function()? _onPreferencesReplaced;

  static const formatId = 'gym-tracker-backup';
  static const formatVersion = 1;

  /// Prefijos de preferencias que viajan en la copia (y que una
  /// restauración reemplaza).
  static const preferencePrefixes = <String>[
    'settings.',
    'health.',
    'demo.',
    'training.',
  ];

  /// Prefijos que borra [clearAllData] (los `settings.*` se conservan).
  static const _wipedPreferencePrefixes = <String>[
    'health.',
    'demo.',
    'training.',
  ];

  static const _tables = <String>[
    'exercises',
    'routines',
    'routineDays',
    'routineExercises',
    'workoutSessions',
    'loggedExercises',
    'loggedSets',
    'bodyweightEntries',
  ];

  /// Nombre de archivo sugerido: `gym-tracker-backup-2026-12-03-1922.json`.
  static String fileNameFor(DateTime when) {
    String two(int v) => v.toString().padLeft(2, '0');
    final l = when.toLocal();
    return 'gym-tracker-backup-${l.year}-${two(l.month)}-${two(l.day)}-'
        '${two(l.hour)}${two(l.minute)}.json';
  }

  static bool _isManagedPreference(String key) =>
      preferencePrefixes.any(key.startsWith);

  // ─── Exportar ──────────────────────────────────────────────────────────

  /// Serializa toda la base de datos y las preferencias a JSON. No guarda
  /// nada: para descargarlo usa `saveTextFile` y después
  /// `SettingsNotifier.recordBackupExported()`.
  Future<String> exportJson() async {
    final rows = await _db.transaction(_collectRows);
    final preferences = <String, Object>{};
    final keys = _prefs.getKeys().where(_isManagedPreference).toList()..sort();
    for (final key in keys) {
      final value = _prefs.get(key);
      if (value != null) preferences[key] = value;
    }
    return jsonEncode({
      'format': formatId,
      'version': formatVersion,
      'exportedAt': _clock().toUtc().toIso8601String(),
      'data': {
        'exercises': rows.exercises.map(_exerciseToJson).toList(),
        'routines': rows.routines.map(_routineToJson).toList(),
        'routineDays': rows.routineDays.map(_routineDayToJson).toList(),
        'routineExercises':
            rows.routineExercises.map(_routineExerciseToJson).toList(),
        'workoutSessions': rows.sessions.map(_sessionToJson).toList(),
        'loggedExercises':
            rows.loggedExercises.map(_loggedExerciseToJson).toList(),
        'loggedSets': rows.sets.map(_setToJson).toList(),
        'bodyweightEntries': rows.bodyweight.map(_bodyweightToJson).toList(),
      },
      'preferences': preferences,
    });
  }

  Future<_BackupRows> _collectRows() async {
    final exercises = await (_db.select(_db.exercises)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final routines = await (_db.select(_db.routines)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final days = await (_db.select(_db.routineDays)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final routineExercises = await (_db.select(_db.routineExercises)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final sessions = await (_db.select(_db.workoutSessions)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final logged = await (_db.select(_db.loggedExercises)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final sets = await (_db.select(_db.loggedSets)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final bodyweight = await (_db.select(_db.bodyweightEntries)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();

    final exerciseById = {for (final e in exercises) e.id: e};
    final routineById = {for (final r in routines) r.id: r};
    final dayById = {for (final d in days) d.id: d};

    // Rutinas → días → ejercicios de rutina vivos (padre vivo incluido).
    final aliveRoutineIds = {
      for (final r in routines)
        if (r.deletedAt == null) r.id,
    };
    final aliveDayIds = {
      for (final d in days)
        if (d.deletedAt == null && aliveRoutineIds.contains(d.routineId)) d.id,
    };
    final outRoutineExercises = [
      for (final re in routineExercises)
        if (re.deletedAt == null &&
            aliveDayIds.contains(re.routineDayId) &&
            exerciseById.containsKey(re.exerciseId))
          re,
    ];

    // Sesiones vivas → ejercicios registrados → series.
    final outDayIds = {...aliveDayIds};
    final outRoutineIds = {...aliveRoutineIds};
    final outSessions = <WorkoutSessionRow>[];
    for (final s in sessions) {
      if (s.deletedAt != null) continue;
      final dayId = s.routineDayId;
      if (dayId == null || outDayIds.contains(dayId)) {
        outSessions.add(s);
        continue;
      }
      final day = dayById[dayId];
      if (day == null || !routineById.containsKey(day.routineId)) {
        // Referencia rota (no debería ocurrir con las FK activas).
        outSessions.add(s.copyWith(routineDayId: const Value(null)));
        continue;
      }
      // Día (y rutina) borrados pero referenciados: viajan como lápida.
      outDayIds.add(dayId);
      outRoutineIds.add(day.routineId);
      outSessions.add(s);
    }
    final sessionIds = {for (final s in outSessions) s.id};
    final outLogged = [
      for (final l in logged)
        if (l.deletedAt == null &&
            sessionIds.contains(l.sessionId) &&
            exerciseById.containsKey(l.exerciseId))
          l,
    ];
    final loggedIds = {for (final l in outLogged) l.id};
    final outSets = [
      for (final s in sets)
        if (s.deletedAt == null && loggedIds.contains(s.loggedExerciseId)) s,
    ];

    // Ejercicios: todos los vivos + los borrados que siguen referenciados.
    final referencedExerciseIds = {
      for (final l in outLogged) l.exerciseId,
      for (final re in outRoutineExercises) re.exerciseId,
    };
    final outExercises = [
      for (final e in exercises)
        if (e.deletedAt == null || referencedExerciseIds.contains(e.id)) e,
    ];

    return _BackupRows(
      exercises: outExercises,
      routines: [
        for (final r in routines)
          if (outRoutineIds.contains(r.id)) r,
      ],
      routineDays: [
        for (final d in days)
          if (outDayIds.contains(d.id)) d,
      ],
      routineExercises: outRoutineExercises,
      sessions: outSessions,
      loggedExercises: outLogged,
      sets: outSets,
      bodyweight: bodyweight,
    );
  }

  // ─── Importar ──────────────────────────────────────────────────────────

  /// Valida [json] sin tocar nada y devuelve lo que contiene. Úsalo para
  /// pedir confirmación antes de [importJson]. Lanza
  /// [BackupFormatException] si el archivo no es válido.
  BackupSummary previewJson(String json) => _parse(json).summary;

  /// Restaura una copia: REEMPLAZA todos los datos y las preferencias
  /// `settings.*`, `health.*` y `demo.*` por los de [json].
  ///
  /// Primero valida el archivo entero (formato, versión, tipos y referencias
  /// entre tablas) y lanza [BackupFormatException] sin tocar nada si algo
  /// falla. Después, en UNA transacción, borra todas las filas de todas las
  /// tablas (hijas primero), inserta las de la copia y restaura las
  /// preferencias; si algo falla dentro, la transacción se deshace y las
  /// preferencias vuelven a como estaban.
  Future<BackupSummary> importJson(String json) async {
    final backup = _parse(json);
    final snapshot = _snapshotManagedPreferences();
    try {
      await _db.transaction(() async {
        await _deleteAllRows();
        await _db.batch((b) {
          b.insertAll(_db.exercises, backup.rows.exercises);
          b.insertAll(_db.routines, backup.rows.routines);
          b.insertAll(_db.routineDays, backup.rows.routineDays);
          b.insertAll(_db.routineExercises, backup.rows.routineExercises);
          b.insertAll(_db.workoutSessions, backup.rows.sessions);
          b.insertAll(_db.loggedExercises, backup.rows.loggedExercises);
          b.insertAll(_db.loggedSets, backup.rows.sets);
          b.insertAll(_db.bodyweightEntries, backup.rows.bodyweight);
        });
        await _replaceManagedPreferences(backup.preferences);
      });
    } catch (_) {
      await _restorePreferences(snapshot);
      rethrow;
    }
    _onPreferencesReplaced?.call();
    return backup.summary;
  }

  // ─── Borrar todo ───────────────────────────────────────────────────────

  /// Borra sesiones (con ejercicios y series), rutinas y pesos corporales, y
  /// las preferencias `health.*` (sueño, agua, energía, objetivos) y
  /// `demo.*`. Conserva todos los ejercicios (catálogo y propios) y los
  /// ajustes (`settings.*`).
  Future<void> clearAllData() async {
    await _db.transaction(() async {
      await _db.delete(_db.loggedSets).go();
      await _db.delete(_db.loggedExercises).go();
      await _db.delete(_db.workoutSessions).go();
      await _db.delete(_db.routineExercises).go();
      await _db.delete(_db.routineDays).go();
      await _db.delete(_db.routines).go();
      await _db.delete(_db.bodyweightEntries).go();
    });
    final keys = _prefs
        .getKeys()
        .where((k) => _wipedPreferencePrefixes.any(k.startsWith))
        .toList();
    for (final key in keys) {
      await _prefs.remove(key);
    }
    _onPreferencesReplaced?.call();
  }

  Future<void> _deleteAllRows() async {
    await _db.delete(_db.loggedSets).go();
    await _db.delete(_db.loggedExercises).go();
    await _db.delete(_db.workoutSessions).go();
    await _db.delete(_db.routineExercises).go();
    await _db.delete(_db.routineDays).go();
    await _db.delete(_db.routines).go();
    await _db.delete(_db.bodyweightEntries).go();
    await _db.delete(_db.exercises).go();
  }

  Map<String, Object> _snapshotManagedPreferences() => {
        for (final key in _prefs.getKeys().where(_isManagedPreference))
          if (_prefs.get(key) case final Object value) key: value,
      };

  Future<void> _replaceManagedPreferences(Map<String, Object> values) async {
    final existing = _prefs.getKeys().where(_isManagedPreference).toList();
    for (final key in existing) {
      await _prefs.remove(key);
    }
    for (final entry in values.entries) {
      await _writePreference(entry.key, entry.value);
    }
  }

  Future<void> _restorePreferences(Map<String, Object> snapshot) async {
    try {
      await _replaceManagedPreferences(snapshot);
    } catch (_) {
      // Mejor esfuerzo: el error original es el que importa.
    }
  }

  Future<void> _writePreference(String key, Object value) async {
    final ok = switch (value) {
      bool v => await _prefs.setBool(key, v),
      int v => await _prefs.setInt(key, v),
      double v => await _prefs.setDouble(key, v),
      String v => await _prefs.setString(key, v),
      List v => await _prefs.setStringList(
          key,
          [for (final e in v) e as String],
        ),
      _ => throw StateError('Tipo de preferencia no soportado: $key'),
    };
    if (!ok) throw StateError('No se pudo guardar la preferencia $key');
  }

  // ─── Lectura y validación ──────────────────────────────────────────────

  _ParsedBackup _parse(String json) {
    final Object? root;
    try {
      root = jsonDecode(json);
    } on FormatException catch (e) {
      throw BackupFormatException(
        'El archivo no es una copia de seguridad válida (no es JSON).',
        details: e.message,
      );
    }
    if (root is! Map<String, dynamic> || root['format'] != formatId) {
      throw const BackupFormatException(
        'Este archivo no es una copia de seguridad de Gym Tracker.',
      );
    }
    final version = root['version'];
    if (version is! int || version < 1) {
      throw BackupFormatException(
        'La copia de seguridad no indica una versión de formato válida.',
        details: 'version: $version',
      );
    }
    if (version > formatVersion) {
      throw BackupFormatException(
        'Esta copia se hizo con una versión más reciente de Gym Tracker '
        '(formato v$version). Actualiza la app para poder restaurarla.',
        details: 'version: $version, soportada: $formatVersion',
      );
    }
    final exportedAtRaw = root['exportedAt'];
    final exportedAt = exportedAtRaw is String
        ? DateTime.tryParse(exportedAtRaw)?.toLocal()
        : null;

    final data = root['data'];
    if (data is! Map<String, dynamic>) {
      throw const BackupFormatException(
        'La copia de seguridad está incompleta: no contiene datos.',
        details: 'falta "data"',
      );
    }
    // Todas las tablas deben estar: una copia truncada no puede vaciar nada.
    final lists = <String, List<dynamic>>{};
    for (final name in _tables) {
      final list = data[name];
      if (list is! List) {
        throw BackupFormatException(
          'La copia de seguridad está incompleta: falta "$name".',
          details: 'data.$name no es una lista',
        );
      }
      lists[name] = list;
    }
    List<_Row> table(String name) {
      final list = lists[name]!;
      return [
        for (var i = 0; i < list.length; i++) _Row.of(name, i, list[i]),
      ];
    }

    final rows = _BackupRows(
      exercises: table('exercises').map(_exerciseFromJson).toList(),
      routines: table('routines').map(_routineFromJson).toList(),
      routineDays: table('routineDays').map(_routineDayFromJson).toList(),
      routineExercises:
          table('routineExercises').map(_routineExerciseFromJson).toList(),
      sessions: table('workoutSessions').map(_sessionFromJson).toList(),
      loggedExercises:
          table('loggedExercises').map(_loggedExerciseFromJson).toList(),
      sets: table('loggedSets').map(_setFromJson).toList(),
      bodyweight: table('bodyweightEntries').map(_bodyweightFromJson).toList(),
    );
    _checkIntegrity(rows);

    final rawPrefs = root['preferences'];
    if (rawPrefs != null && rawPrefs is! Map<String, dynamic>) {
      throw const BackupFormatException(
        'La copia de seguridad está dañada: las preferencias no son válidas.',
        details: '"preferences" no es un objeto',
      );
    }
    final preferences = <String, Object>{};
    for (final entry in (rawPrefs as Map<String, dynamic>? ?? const {})
        .entries) {
      if (!_isManagedPreference(entry.key)) continue; // claves ajenas: fuera
      final Object? value = entry.value;
      final Object parsed = switch (value) {
        bool() || int() || double() || String() => value!,
        List list when list.every((e) => e is String) =>
          list.cast<String>().toList(),
        _ => throw BackupFormatException(
            'La copia de seguridad está dañada: las preferencias no son '
            'válidas.',
            details: 'preferences.${entry.key}: $value',
          ),
      };
      preferences[entry.key] = parsed;
    }

    return _ParsedBackup(
      rows: rows,
      preferences: preferences,
      summary: BackupSummary(
        exportedAt: exportedAt,
        exercises: rows.exercises.length,
        routines: rows.routines.length,
        routineDays: rows.routineDays.length,
        routineExercises: rows.routineExercises.length,
        sessions: rows.sessions.length,
        loggedExercises: rows.loggedExercises.length,
        sets: rows.sets.length,
        bodyweightEntries: rows.bodyweight.length,
        preferences: preferences.length,
      ),
    );
  }

  /// Ids únicos y referencias entre tablas resolubles: lo mismo que exigirían
  /// las claves foráneas al insertar, pero antes de borrar nada.
  void _checkIntegrity(_BackupRows rows) {
    Set<String> ids(String table, Iterable<String> values) {
      final set = <String>{};
      for (final id in values) {
        if (!set.add(id)) {
          throw BackupFormatException(
            'La copia de seguridad está dañada: hay registros duplicados.',
            details: '$table: id repetido $id',
          );
        }
      }
      return set;
    }

    void ref(String table, String id, String field, String target,
        Set<String> targets) {
      if (!targets.contains(id)) {
        throw BackupFormatException(
          'La copia de seguridad está dañada: hay registros que apuntan a '
          'datos que no existen.',
          details: '$table.$field → $target "$id" no existe',
        );
      }
    }

    final exerciseIds = ids('exercises', rows.exercises.map((e) => e.id));
    final routineIds = ids('routines', rows.routines.map((e) => e.id));
    final dayIds = ids('routineDays', rows.routineDays.map((e) => e.id));
    ids('routineExercises', rows.routineExercises.map((e) => e.id));
    final sessionIds = ids('workoutSessions', rows.sessions.map((e) => e.id));
    final loggedIds =
        ids('loggedExercises', rows.loggedExercises.map((e) => e.id));
    ids('loggedSets', rows.sets.map((e) => e.id));
    ids('bodyweightEntries', rows.bodyweight.map((e) => e.id));

    for (final d in rows.routineDays) {
      ref('routineDays', d.routineId, 'routineId', 'routines', routineIds);
    }
    for (final re in rows.routineExercises) {
      ref('routineExercises', re.routineDayId, 'routineDayId', 'routineDays',
          dayIds);
      ref('routineExercises', re.exerciseId, 'exerciseId', 'exercises',
          exerciseIds);
    }
    for (final s in rows.sessions) {
      final dayId = s.routineDayId;
      if (dayId != null) {
        ref('workoutSessions', dayId, 'routineDayId', 'routineDays', dayIds);
      }
    }
    for (final l in rows.loggedExercises) {
      ref('loggedExercises', l.sessionId, 'sessionId', 'workoutSessions',
          sessionIds);
      ref('loggedExercises', l.exerciseId, 'exerciseId', 'exercises',
          exerciseIds);
    }
    for (final s in rows.sets) {
      ref('loggedSets', s.loggedExerciseId, 'loggedExerciseId',
          'loggedExercises', loggedIds);
    }
  }

  // ─── Filas ⇄ JSON ──────────────────────────────────────────────────────

  static String? _date(DateTime? d) => d?.toUtc().toIso8601String();

  static Map<String, Object?> _exerciseToJson(ExerciseRow e) => {
        'id': e.id,
        'name': e.name,
        'primaryMuscles': [for (final m in e.primaryMuscles) m.name],
        'secondaryMuscles': [for (final m in e.secondaryMuscles) m.name],
        'equipment': e.equipment,
        'source': e.source.name,
        'sourceId': e.sourceId,
        'isCompound': e.isCompound,
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static ExerciseRow _exerciseFromJson(_Row r) => ExerciseRow(
        id: r.string('id'),
        name: r.string('name'),
        primaryMuscles: r.muscles('primaryMuscles'),
        secondaryMuscles: r.muscles('secondaryMuscles'),
        equipment: r.stringOrNull('equipment'),
        source: r.catalogSource('source'),
        sourceId: r.stringOrNull('sourceId'),
        isCompound: r.boolean('isCompound'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );

  static Map<String, Object?> _routineToJson(RoutineRow e) => {
        'id': e.id,
        'name': e.name,
        'description': e.description,
        'isArchived': e.isArchived,
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static RoutineRow _routineFromJson(_Row r) => RoutineRow(
        id: r.string('id'),
        name: r.string('name'),
        description: r.stringOrNull('description'),
        isArchived: r.boolean('isArchived'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );

  static Map<String, Object?> _routineDayToJson(RoutineDayRow e) => {
        'id': e.id,
        'routineId': e.routineId,
        'name': e.name,
        'orderInRoutine': e.orderInRoutine,
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static RoutineDayRow _routineDayFromJson(_Row r) => RoutineDayRow(
        id: r.string('id'),
        routineId: r.string('routineId'),
        name: r.string('name'),
        orderInRoutine: r.integer('orderInRoutine'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );

  static Map<String, Object?> _routineExerciseToJson(RoutineExerciseRow e) => {
        'id': e.id,
        'routineDayId': e.routineDayId,
        'exerciseId': e.exerciseId,
        'orderInDay': e.orderInDay,
        'targetSets': e.targetSets,
        'targetRepsMin': e.targetRepsMin,
        'targetRepsMax': e.targetRepsMax,
        'notes': e.notes,
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static RoutineExerciseRow _routineExerciseFromJson(_Row r) =>
      RoutineExerciseRow(
        id: r.string('id'),
        routineDayId: r.string('routineDayId'),
        exerciseId: r.string('exerciseId'),
        orderInDay: r.integer('orderInDay'),
        targetSets: r.integer('targetSets'),
        targetRepsMin: r.integer('targetRepsMin'),
        targetRepsMax: r.integer('targetRepsMax'),
        notes: r.stringOrNull('notes'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );

  static Map<String, Object?> _sessionToJson(WorkoutSessionRow e) => {
        'id': e.id,
        'routineDayId': e.routineDayId,
        'startedAt': _date(e.startedAt),
        'endedAt': _date(e.endedAt),
        'notes': e.notes,
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static WorkoutSessionRow _sessionFromJson(_Row r) => WorkoutSessionRow(
        id: r.string('id'),
        routineDayId: r.stringOrNull('routineDayId'),
        startedAt: r.date('startedAt'),
        endedAt: r.dateOrNull('endedAt'),
        notes: r.stringOrNull('notes'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );

  static Map<String, Object?> _loggedExerciseToJson(LoggedExerciseRow e) => {
        'id': e.id,
        'sessionId': e.sessionId,
        'exerciseId': e.exerciseId,
        'orderInSession': e.orderInSession,
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static LoggedExerciseRow _loggedExerciseFromJson(_Row r) =>
      LoggedExerciseRow(
        id: r.string('id'),
        sessionId: r.string('sessionId'),
        exerciseId: r.string('exerciseId'),
        orderInSession: r.integer('orderInSession'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );

  static Map<String, Object?> _setToJson(LoggedSetRow e) => {
        'id': e.id,
        'loggedExerciseId': e.loggedExerciseId,
        'setNumber': e.setNumber,
        'weightKg': e.weightKg,
        'reps': e.reps,
        'rpe': e.rpe,
        'isWarmup': e.isWarmup,
        'isCompleted': e.isCompleted,
        'restSeconds': e.restSeconds,
        'completedAt': _date(e.completedAt),
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static LoggedSetRow _setFromJson(_Row r) => LoggedSetRow(
        id: r.string('id'),
        loggedExerciseId: r.string('loggedExerciseId'),
        setNumber: r.integer('setNumber'),
        weightKg: r.real('weightKg'),
        reps: r.integer('reps'),
        rpe: r.realOrNull('rpe'),
        isWarmup: r.boolean('isWarmup'),
        isCompleted: r.boolean('isCompleted'),
        restSeconds: r.integerOrNull('restSeconds'),
        completedAt: r.dateOrNull('completedAt'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );

  static Map<String, Object?> _bodyweightToJson(BodyweightEntryRow e) => {
        'id': e.id,
        'weightKg': e.weightKg,
        'measuredAt': _date(e.measuredAt),
        'createdAt': _date(e.createdAt),
        'updatedAt': _date(e.updatedAt),
        'deletedAt': _date(e.deletedAt),
      };

  static BodyweightEntryRow _bodyweightFromJson(_Row r) => BodyweightEntryRow(
        id: r.string('id'),
        weightKg: r.real('weightKg'),
        measuredAt: r.date('measuredAt'),
        createdAt: r.date('createdAt'),
        updatedAt: r.date('updatedAt'),
        deletedAt: r.dateOrNull('deletedAt'),
      );
}

class _BackupRows {
  const _BackupRows({
    required this.exercises,
    required this.routines,
    required this.routineDays,
    required this.routineExercises,
    required this.sessions,
    required this.loggedExercises,
    required this.sets,
    required this.bodyweight,
  });

  final List<ExerciseRow> exercises;
  final List<RoutineRow> routines;
  final List<RoutineDayRow> routineDays;
  final List<RoutineExerciseRow> routineExercises;
  final List<WorkoutSessionRow> sessions;
  final List<LoggedExerciseRow> loggedExercises;
  final List<LoggedSetRow> sets;
  final List<BodyweightEntryRow> bodyweight;
}

class _ParsedBackup {
  const _ParsedBackup({
    required this.rows,
    required this.preferences,
    required this.summary,
  });

  final _BackupRows rows;
  final Map<String, Object> preferences;
  final BackupSummary summary;
}

/// Lector tipado de una fila JSON que traduce cualquier dato inesperado a
/// [BackupFormatException].
class _Row {
  _Row._(this.table, this.index, this.map);

  factory _Row.of(String table, int index, Object? value) {
    if (value is! Map<String, dynamic>) {
      throw BackupFormatException(
        'La copia de seguridad está dañada: hay datos no válidos en '
        '"$table".',
        details: '$table[$index] no es un objeto',
      );
    }
    return _Row._(table, index, value);
  }

  final String table;
  final int index;
  final Map<String, dynamic> map;

  Never _invalid(String field, String expected) {
    throw BackupFormatException(
      'La copia de seguridad está dañada: hay datos no válidos en "$table".',
      details: '$table[$index].$field: se esperaba $expected y hay '
          '${map[field]}',
    );
  }

  String string(String field) {
    final v = map[field];
    if (v is String) return v;
    _invalid(field, 'un texto');
  }

  String? stringOrNull(String field) {
    final v = map[field];
    if (v == null || v is String) return v as String?;
    _invalid(field, 'un texto o null');
  }

  int integer(String field) {
    final v = map[field];
    if (v is int) return v;
    if (v is double && v == v.roundToDouble() && v.isFinite) return v.toInt();
    _invalid(field, 'un entero');
  }

  int? integerOrNull(String field) =>
      map[field] == null ? null : integer(field);

  double real(String field) {
    final v = map[field];
    if (v is num && v.isFinite) return v.toDouble();
    _invalid(field, 'un número');
  }

  double? realOrNull(String field) => map[field] == null ? null : real(field);

  bool boolean(String field) {
    final v = map[field];
    if (v is bool) return v;
    _invalid(field, 'true/false');
  }

  DateTime date(String field) {
    final v = map[field];
    if (v is String) {
      final parsed = DateTime.tryParse(v);
      if (parsed != null) return parsed;
    }
    _invalid(field, 'una fecha ISO-8601');
  }

  DateTime? dateOrNull(String field) => map[field] == null ? null : date(field);

  List<MuscleGroup> muscles(String field) {
    final v = map[field];
    if (v is List) {
      final result = <MuscleGroup>[];
      for (final name in v) {
        final muscle = name is String ? _muscleByName[name] : null;
        if (muscle == null) _invalid(field, 'grupos musculares conocidos');
        result.add(muscle);
      }
      return result;
    }
    _invalid(field, 'una lista de grupos musculares');
  }

  CatalogSource catalogSource(String field) {
    final v = map[field];
    final source = v is String ? _sourceByName[v] : null;
    if (source != null) return source;
    _invalid(field, 'una fuente de catálogo conocida');
  }

  static final _muscleByName = MuscleGroup.values.asNameMap();
  static final _sourceByName = CatalogSource.values.asNameMap();
}
