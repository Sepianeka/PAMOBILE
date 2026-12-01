import 'dart:io';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Penyimpanan Hive lokal dan import satu kali dari database SQLite lama.
class DbHelper {
  DbHelper._();
  static final DbHelper instance = DbHelper._();

  static const _boxName = 'coinwise';
  static const _migrationKey = '__meta__:sqliteMigrationV1';
  static const _tables = [
    'users',
    'holdings',
    'watchlist',
    'blockchain',
    'skor_game',
    'saran_kesan',
    'cache',
    'expenses',
  ];
  static const _idTables = [
    'users',
    'blockchain',
    'skor_game',
    'saran_kesan',
    'expenses',
  ];

  late Box<dynamic> _box;
  Future<void>? _initializing;
  final Map<String, int> _nextIds = {};

  Future<void> init() => _initializing ??= _open();

  Future<void> _open() async {
    await Hive.initFlutter();
    _box = await Hive.openBox<dynamic>(_boxName);
    await _migrateFromSqlite();
    for (final table in _idTables) {
      _nextIds[table] = (_box.get(_nextIdKey(table)) as int?) ?? 0;
    }
  }

  Future<void> _migrateFromSqlite() async {
    if (_box.get(_migrationKey) == true) return;

    final path = p.join(await getDatabasesPath(), 'coinwise.db');
    if (!await File(path).exists()) {
      await _box.put(_migrationKey, true);
      return;
    }

    final legacy = await openDatabase(path, readOnly: true);
    try {
      final tables = (await legacy.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
          .map((row) => row['name'] as String)
          .toSet();
      final records = <String, dynamic>{};
      final counters = <String, int>{};

      for (final table in _tables) {
        if (!tables.contains(table)) continue;
        for (final row in await legacy.query(table)) {
          final value = Map<String, dynamic>.from(row);
          final Object key;
          if (table == 'cache') {
            key = value['key'] as String;
          } else if (table == 'holdings' || table == 'watchlist') {
            key = '${value['user_id']}:${value['symbol']}';
          } else {
            key = value['id'] as int;
          }
          records[recordKey(table, key)] = value;

          if (_idTables.contains(table)) {
            final id = value['id'] as int;
            if (id > (counters[table] ?? 0)) counters[table] = id;
          }
        }
      }

      for (final entry in counters.entries) {
        records[_nextIdKey(entry.key)] = entry.value;
      }
      if (records.isNotEmpty) await _box.putAll(records);
      await _box.put(_migrationKey, true);
    } finally {
      await legacy.close();
    }
  }

  static String recordKey(String table, Object key) => '$table:$key';

  static String _nextIdKey(String table) => '__meta__:nextId:$table';

  List<Map<String, dynamic>> rows(String table) {
    final prefix = '$table:';
    return _box
        .toMap()
        .entries
        .where((entry) =>
            entry.key is String && (entry.key as String).startsWith(prefix))
        .map((entry) => Map<String, dynamic>.from(entry.value as Map))
        .toList();
  }

  Map<String, dynamic>? row(String table, Object key) {
    final value = _box.get(recordKey(table, key));
    return value == null ? null : Map<String, dynamic>.from(value as Map);
  }

  Future<void> put(String table, Object key, Map<String, dynamic> value) =>
      _box.put(recordKey(table, key), Map<String, dynamic>.from(value));

  Future<int> insert(
    String table,
    Map<String, dynamic> value, {
    Map<String, Map<String, dynamic>> additionalRecords = const {},
  }) async {
    final id = (_nextIds[table] ?? 0) + 1;
    _nextIds[table] = id;
    final records = <String, dynamic>{
      recordKey(table, id): {...value, 'id': id},
      _nextIdKey(table): id,
      ...additionalRecords,
    };
    await _box.putAll(records);
    return id;
  }

  Future<void> delete(String table, Object key) =>
      _box.delete(recordKey(table, key));

  Future<void> deleteWhere(
    String table,
    bool Function(Map<String, dynamic>) predicate,
  ) async {
    final prefix = '$table:';
    final keys = <dynamic>[];
    for (final entry in _box.toMap().entries) {
      if (entry.key is String &&
          (entry.key as String).startsWith(prefix) &&
          predicate(Map<String, dynamic>.from(entry.value as Map))) {
        keys.add(entry.key);
      }
    }
    await _box.deleteAll(keys);
  }

  Future<void> putCache(String key, String value) =>
      put('cache', key, {'key': key, 'value': value});

  Future<String?> getCache(String key) async =>
      row('cache', key)?['value'] as String?;
}
