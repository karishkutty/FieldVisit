import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'visit.dart';

class VisitStore {
  VisitStore({Database? database}) : _database = database;
  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    if (_database != null) return _database!;
    return _opening ??= _open().whenComplete(() {
      _opening = null;
    });
  }

  Future<Database> _open() async {
    final dir = await getApplicationDocumentsDirectory();
    _database = await openDatabase(
      p.join(dir.path, 'visits.db'),
      version: 1,
      onCreate: (db, version) => db.execute('''
        CREATE TABLE visits (
          id TEXT PRIMARY KEY,
          shop_name TEXT NOT NULL,
          outcome TEXT NOT NULL,
          note TEXT NOT NULL,
          photo_path TEXT NOT NULL,
          created_at TEXT NOT NULL,
          sync_status TEXT NOT NULL,
          sync_error TEXT
        )
      '''),
    );
    return _database!;
  }

  Future<void> insert(Visit visit) async {
    final db = await database;
    await db.insert('visits', visit.toMap());
  }

  Future<List<Visit>> today() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).toIso8601String();
    final end = DateTime(now.year, now.month, now.day + 1).toIso8601String();
    final db = await database;
    final rows = await db.query('visits',
        where: 'created_at >= ? AND created_at < ?',
        whereArgs: [start, end],
        orderBy: 'created_at DESC');
    return rows.map(Visit.fromMap).toList();
  }

  Future<List<Visit>> needingSync() async {
    final db = await database;
    final rows = await db.query('visits',
        where: "sync_status != 'synced'", orderBy: 'created_at ASC');
    return rows.map(Visit.fromMap).toList();
  }

  Future<void> setSyncState(String id, String status, {String? error}) async {
    final db = await database;
    final count = await db.update(
        'visits', {'sync_status': status, 'sync_error': error},
        where: 'id = ?', whereArgs: [id]);
    if (count != 1) throw StateError('Visit missing');
  }

  Future<void> close() async {
    final db = _database ?? await _opening;
    if (db != null) await db.close();
  }
}
