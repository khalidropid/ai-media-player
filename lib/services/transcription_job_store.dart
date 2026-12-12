import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/media_segment.dart';

class TranscriptionJob {
  const TranscriptionJob({
    required this.source,
    required this.sourcePath,
    required this.sourceSize,
    required this.chunkSeconds,
    required this.status,
    required this.completedChunks,
    required this.segments,
    required this.updatedAt,
    this.lastError,
  });

  final String source;
  final String sourcePath;
  final int sourceSize;
  final int chunkSeconds;
  final String status;
  final Set<int> completedChunks;
  final List<MediaSegment> segments;
  final DateTime updatedAt;
  final String? lastError;

  bool get isComplete => status == 'completed';
}

class TranscriptionJobStore {
  TranscriptionJobStore({String? databasePath}) : _databasePath = databasePath;

  final String? _databasePath;
  Database? _connection;

  Future<Database> get _db async {
    if (_connection != null) return _connection!;
    _connection = await openDatabase(
      _databasePath ?? p.join(await getDatabasesPath(), 'transcription_jobs.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE transcription_jobs (
            source TEXT PRIMARY KEY,
            source_path TEXT NOT NULL,
            source_size INTEGER NOT NULL,
            chunk_seconds INTEGER NOT NULL,
            status TEXT NOT NULL,
            completed_chunks_json TEXT NOT NULL,
            segments_json TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            last_error TEXT
          )
        ''');
      },
    );
    return _connection!;
  }

  Future<TranscriptionJob> prepare({
    required String source,
    required String sourcePath,
    required int sourceSize,
    required int chunkSeconds,
  }) async {
    final db = await _db;
    final rows = await db.query(
      'transcription_jobs',
      where: 'source = ?',
      whereArgs: [source],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      final existing = _fromRow(rows.first);
      if (existing.sourcePath == sourcePath &&
          existing.sourceSize == sourceSize &&
          existing.chunkSeconds == chunkSeconds &&
          !existing.isComplete) {
        await setStatus(source, 'processing');
        return (await load(source))!;
      }
    }

    await db.insert(
      'transcription_jobs',
      {
        'source': source,
        'source_path': sourcePath,
        'source_size': sourceSize,
        'chunk_seconds': chunkSeconds,
        'status': 'processing',
        'completed_chunks_json': '[]',
        'segments_json': '[]',
        'updated_at': DateTime.now().toIso8601String(),
        'last_error': null,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return (await load(source))!;
  }

  Future<TranscriptionJob?> load(String source) async {
    final rows = await (await _db).query(
      'transcription_jobs',
      where: 'source = ?',
      whereArgs: [source],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  Future<void> saveChunk({
    required String source,
    required int chunkIndex,
    required List<MediaSegment> segments,
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'transcription_jobs',
        where: 'source = ?',
        whereArgs: [source],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transcription job was not found.');
      final current = _fromRow(rows.first);
      final completed = {...current.completedChunks, chunkIndex};
      final byId = <String, MediaSegment>{
        for (final item in current.segments) item.id: item,
        for (final item in segments) item.id: item,
      };
      final merged = byId.values.toList()
        ..sort((a, b) => a.start.compareTo(b.start));
      await txn.update(
        'transcription_jobs',
        {
          'completed_chunks_json': jsonEncode(completed.toList()..sort()),
          'segments_json': jsonEncode(merged.map((item) => item.toJson()).toList()),
          'updated_at': DateTime.now().toIso8601String(),
          'last_error': null,
        },
        where: 'source = ?',
        whereArgs: [source],
      );
    });
  }

  Future<void> setStatus(String source, String status, {String? error}) async {
    await (await _db).update(
      'transcription_jobs',
      {
        'status': status,
        'updated_at': DateTime.now().toIso8601String(),
        'last_error': error,
      },
      where: 'source = ?',
      whereArgs: [source],
    );
  }

  TranscriptionJob _fromRow(Map<String, Object?> row) {
    final chunks = jsonDecode(row['completed_chunks_json']! as String);
    final rawSegments = jsonDecode(row['segments_json']! as String);
    return TranscriptionJob(
      source: row['source']! as String,
      sourcePath: row['source_path']! as String,
      sourceSize: row['source_size']! as int,
      chunkSeconds: row['chunk_seconds']! as int,
      status: row['status']! as String,
      completedChunks: chunks is List
          ? chunks.whereType<num>().map((value) => value.toInt()).toSet()
          : <int>{},
      segments: rawSegments is List
          ? rawSegments
              .whereType<Map>()
              .map((item) => MediaSegment.fromJson(Map<String, dynamic>.from(item)))
              .toList()
          : <MediaSegment>[],
      updatedAt: DateTime.tryParse(row['updated_at']! as String) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      lastError: row['last_error'] as String?,
    );
  }

  Future<void> close() async {
    await _connection?.close();
    _connection = null;
  }
}
