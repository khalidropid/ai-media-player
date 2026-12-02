import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/media_segment.dart';

class TranscriptCache {
  TranscriptCache({String? databasePath}) : _databasePath = databasePath;

  final String? _databasePath;
  Database? _connection;

  Future<Database> get _db async {
    if (_connection != null) return _connection!;
    final path = _databasePath ??
        p.join(await getDatabasesPath(), 'ai_media_player_library.db');
    _connection = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE transcripts (
            source TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            saved_at TEXT NOT NULL,
            segments_json TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE offline_media (
            source TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            local_path TEXT NOT NULL,
            size_bytes INTEGER NOT NULL,
            saved_at TEXT NOT NULL
          )
        ''');
      },
    );
    return _connection!;
  }

  Future<List<CachedTranscript>> all() async {
    final rows = await (await _db).query('transcripts', orderBy: 'saved_at DESC');
    return rows.map(CachedTranscript.fromRow).toList();
  }

  Future<void> save({
    required String source,
    required String title,
    required List<MediaSegment> segments,
  }) async {
    final key = source.trim();
    if (key.isEmpty || segments.isEmpty) return;
    await (await _db).insert(
      'transcripts',
      {
        'source': key,
        'title': title,
        'saved_at': DateTime.now().toIso8601String(),
        'segments_json': jsonEncode(segments.map((s) => s.toJson()).toList()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await (await _db).execute('''
      DELETE FROM transcripts
      WHERE source NOT IN (
        SELECT source FROM transcripts
        ORDER BY saved_at DESC
        LIMIT 20
      )
    ''');
  }

  Future<List<MediaSegment>?> load(String source) async {
    final rows = await (await _db).query(
      'transcripts',
      columns: ['segments_json'],
      where: 'source = ?',
      whereArgs: [source],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final decoded = jsonDecode(rows.first['segments_json']! as String);
    if (decoded is! List) return null;
    return decoded
        .whereType<Map>()
        .map((row) => MediaSegment.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<void> delete(String source) async {
    await (await _db).delete(
      'transcripts',
      where: 'source = ?',
      whereArgs: [source],
    );
  }

  Future<void> clear() async {
    await (await _db).delete('transcripts');
  }

  Future<List<OfflineMedia>> offlineMedia() async {
    final rows = await (await _db).query('offline_media', orderBy: 'saved_at DESC');
    return rows.map(OfflineMedia.fromRow).toList();
  }

  Future<OfflineMedia?> findOfflineMedia(String source) async {
    final rows = await (await _db).query(
      'offline_media',
      where: 'source = ?',
      whereArgs: [source],
      limit: 1,
    );
    return rows.isEmpty ? null : OfflineMedia.fromRow(rows.first);
  }

  Future<OfflineMedia> downloadMedia({
    required String source,
    required String title,
    required String url,
    void Function(int received, int total)? onProgress,
  }) async {
    final existing = await findOfflineMedia(source);
    if (existing != null && await File(existing.localPath).exists()) {
      return existing;
    }

    final directory = await getApplicationDocumentsDirectory();
    final mediaDirectory = Directory(p.join(directory.path, 'offline_media'));
    await mediaDirectory.create(recursive: true);
    final uri = Uri.tryParse(url);
    final lastPart = uri?.pathSegments.isNotEmpty == true
        ? uri!.pathSegments.last
        : '';
    final extension = p.extension(lastPart).toLowerCase();
    final safeExtension = RegExp(r'^\.[a-z0-9]{1,5}$').hasMatch(extension)
        ? extension
        : '.media';
    final safeName = title
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-\u0600-\u06FF]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final file = File(
      p.join(
        mediaDirectory.path,
        '${safeName.isEmpty ? 'media' : safeName}_${DateTime.now().microsecondsSinceEpoch}$safeExtension',
      ),
    );

    try {
      await Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(minutes: 30),
          followRedirects: true,
        ),
      ).download(url, file.path, onReceiveProgress: onProgress);
      final item = OfflineMedia(
        source: source,
        title: title,
        localPath: file.path,
        sizeBytes: await file.length(),
        savedAt: DateTime.now(),
      );
      await (await _db).insert(
        'offline_media',
        item.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (existing != null) {
        final oldFile = File(existing.localPath);
        if (await oldFile.exists()) await oldFile.delete();
      }
      return item;
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }

  Future<void> deleteOfflineMedia(String source) async {
    final item = await findOfflineMedia(source);
    await (await _db).delete(
      'offline_media',
      where: 'source = ?',
      whereArgs: [source],
    );
    if (item != null) {
      final file = File(item.localPath);
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> close() async {
    await _connection?.close();
    _connection = null;
  }
}

class CachedTranscript {
  const CachedTranscript({
    required this.source,
    required this.title,
    required this.savedAt,
    required this.segments,
  });

  final String source;
  final String title;
  final DateTime savedAt;
  final List<MediaSegment> segments;

  factory CachedTranscript.fromRow(Map<String, Object?> row) {
    final decoded = jsonDecode(row['segments_json']! as String);
    final segments = decoded is List
        ? decoded
            .whereType<Map>()
            .map((item) => MediaSegment.fromJson(Map<String, dynamic>.from(item)))
            .toList()
        : <MediaSegment>[];
    return CachedTranscript(
      source: row['source']! as String,
      title: row['title']! as String,
      savedAt: DateTime.tryParse(row['saved_at']! as String) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      segments: segments,
    );
  }
}

class OfflineMedia {
  const OfflineMedia({
    required this.source,
    required this.title,
    required this.localPath,
    required this.sizeBytes,
    required this.savedAt,
  });

  final String source;
  final String title;
  final String localPath;
  final int sizeBytes;
  final DateTime savedAt;

  factory OfflineMedia.fromRow(Map<String, Object?> row) => OfflineMedia(
        source: row['source']! as String,
        title: row['title']! as String,
        localPath: row['local_path']! as String,
        sizeBytes: row['size_bytes']! as int,
        savedAt: DateTime.tryParse(row['saved_at']! as String) ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  Map<String, Object?> toRow() => {
        'source': source,
        'title': title,
        'local_path': localPath,
        'size_bytes': sizeBytes,
        'saved_at': savedAt.toIso8601String(),
      };
}
