import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AskVideoConversationStore {
  AskVideoConversationStore({String? databasePath})
      : _databasePath = databasePath;

  final String? _databasePath;
  Database? _connection;

  Future<Database> get _db async {
    if (_connection != null) return _connection!;
    _connection = await openDatabase(
      _databasePath ?? p.join(await getDatabasesPath(), 'ask_video_conversations.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE conversations (
            source TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            messages_json TEXT NOT NULL
          )
        ''');
      },
    );
    return _connection!;
  }

  Future<List<Map<String, dynamic>>> load(String source) async {
    final key = source.trim();
    if (key.isEmpty) return [];
    final rows = await (await _db).query(
      'conversations',
      columns: ['messages_json'],
      where: 'source = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return [];
    final decoded = jsonDecode(rows.first['messages_json']! as String);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> save({
    required String source,
    required String title,
    required List<Map<String, dynamic>> messages,
  }) async {
    final key = source.trim();
    if (key.isEmpty || messages.isEmpty) return;
    await (await _db).insert(
      'conversations',
      {
        'source': key,
        'title': title,
        'updated_at': DateTime.now().toIso8601String(),
        'messages_json': jsonEncode(messages),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String source) async {
    await (await _db).delete(
      'conversations',
      where: 'source = ?',
      whereArgs: [source],
    );
  }

  Future<void> close() async {
    await _connection?.close();
    _connection = null;
  }
}
