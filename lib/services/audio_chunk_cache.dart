import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Validates and persists the completed audio-split output for a transcription job.
/// A manifest is written only after FFmpeg finishes successfully, so partial
/// output from an interrupted split is never treated as reusable.
class AudioChunkCache {
  static const _manifestName = '.audio_chunks_manifest.json';
  static final _chunkPattern = RegExp(r'^chunk_\d{4}\.ogg);

  static Future<List<File>?> loadIfValid({
    required File source,
    required Directory outputDirectory,
    required int chunkSeconds,
  }) async {
    final manifest = File(p.join(outputDirectory.path, _manifestName));
    if (!await manifest.exists()) return null;

    try {
      final raw = jsonDecode(await manifest.readAsString());
      if (raw is! Map<String, dynamic> || raw['version'] != 1) return null;

      final stat = await source.stat();
      if (raw['sourcePath'] != source.absolute.path ||
          raw['sourceSize'] != stat.size ||
          raw['sourceModifiedMs'] != stat.modified.millisecondsSinceEpoch ||
          raw['chunkSeconds'] != chunkSeconds) {
        return null;
      }

      final entries = raw['chunks'];
      if (entries is! List || entries.isEmpty) return null;

      // The manifest must describe every chunk in the directory. Without this
      // check, an extra chunk left beside a shorter manifest could be silently
      // ignored and the caller would receive an incomplete audio sequence.
      final actualChunkCount = await outputDirectory
          .list()
          .where((entity) =>
              entity is File && _chunkPattern.hasMatch(p.basename(entity.path)))
          .length;
      if (actualChunkCount != entries.length) return null;

      final files = <File>[];
      for (var index = 0; index < entries.length; index++) {
        final entry = entries[index];
        if (entry is! Map<String, dynamic>) return null;
        final expectedName = 'chunk_${index.toString().padLeft(4, '0')}.ogg';
        if (entry['name'] != expectedName) return null;
        final file = File(p.join(outputDirectory.path, expectedName));
        if (!await file.exists()) return null;
        final length = await file.length();
        if (length <= 0 || entry['bytes'] != length) return null;
        files.add(file);
      }
      return files;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    required File source,
    required Directory outputDirectory,
    required int chunkSeconds,
    required List<File> chunks,
  }) async {
    final stat = await source.stat();
    final manifest = File(p.join(outputDirectory.path, _manifestName));
    final temporary = File('${manifest.path}.tmp');
    final payload = {
      'version': 1,
      'sourcePath': source.absolute.path,
      'sourceSize': stat.size,
      'sourceModifiedMs': stat.modified.millisecondsSinceEpoch,
      'chunkSeconds': chunkSeconds,
      'chunks': [
        for (final chunk in chunks)
          {'name': p.basename(chunk.path), 'bytes': await chunk.length()},
      ],
    };
    await temporary.writeAsString(jsonEncode(payload), flush: true);
    if (await manifest.exists()) await manifest.delete();
    await temporary.rename(manifest.path);
  }

  static Future<void> clear(Directory outputDirectory) async {
    if (!await outputDirectory.exists()) return;
    await for (final entity in outputDirectory.list()) {
      if (entity is File &&
          (_chunkPattern.hasMatch(p.basename(entity.path)) ||
              p.basename(entity.path) == _manifestName ||
              p.basename(entity.path) == '$_manifestName.tmp')) {
        await entity.delete();
      }
    }
  }
}
);

  static Future<List<File>?> loadIfValid({
    required File source,
    required Directory outputDirectory,
    required int chunkSeconds,
  }) async {
    final manifest = File(p.join(outputDirectory.path, _manifestName));
    if (!await manifest.exists()) return null;

    try {
      final raw = jsonDecode(await manifest.readAsString());
      if (raw is! Map<String, dynamic> || raw['version'] != 1) return null;

      final stat = await source.stat();
      if (raw['sourcePath'] != source.absolute.path ||
          raw['sourceSize'] != stat.size ||
          raw['sourceModifiedMs'] != stat.modified.millisecondsSinceEpoch ||
          raw['chunkSeconds'] != chunkSeconds) {
        return null;
      }

      final entries = raw['chunks'];
      if (entries is! List || entries.isEmpty) return null;

      // The manifest must describe every chunk in the directory. Without this
      // check, an extra chunk left beside a shorter manifest could be silently
      // ignored and the caller would receive an incomplete audio sequence.
      final actualChunkCount = await outputDirectory
          .list()
          .where((entity) =>
              entity is File && _chunkPattern.hasMatch(p.basename(entity.path)))
          .length;
      if (actualChunkCount != entries.length) return null;

      final files = <File>[];
      for (var index = 0; index < entries.length; index++) {
        final entry = entries[index];
        if (entry is! Map<String, dynamic>) return null;
        final expectedName = 'chunk_${index.toString().padLeft(4, '0')}.ogg';
        if (entry['name'] != expectedName) return null;
        final file = File(p.join(outputDirectory.path, expectedName));
        if (!await file.exists()) return null;
        final length = await file.length();
        if (length <= 0 || entry['bytes'] != length) return null;
        files.add(file);
      }
      return files;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    required File source,
    required Directory outputDirectory,
    required int chunkSeconds,
    required List<File> chunks,
  }) async {
    final stat = await source.stat();
    final manifest = File(p.join(outputDirectory.path, _manifestName));
    final temporary = File('${manifest.path}.tmp');
    final payload = {
      'version': 1,
      'sourcePath': source.absolute.path,
      'sourceSize': stat.size,
      'sourceModifiedMs': stat.modified.millisecondsSinceEpoch,
      'chunkSeconds': chunkSeconds,
      'chunks': [
        for (final chunk in chunks)
          {'name': p.basename(chunk.path), 'bytes': await chunk.length()},
      ],
    };
    await temporary.writeAsString(jsonEncode(payload), flush: true);
    if (await manifest.exists()) await manifest.delete();
    await temporary.rename(manifest.path);
  }

  static Future<void> clear(Directory outputDirectory) async {
    if (!await outputDirectory.exists()) return;
    await for (final entity in outputDirectory.list()) {
      if (entity is File &&
          (_chunkPattern.hasMatch(p.basename(entity.path)) ||
              p.basename(entity.path) == _manifestName ||
              p.basename(entity.path) == '$_manifestName.tmp')) {
        await entity.delete();
      }
    }
  }
}
