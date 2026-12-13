import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_media_player/services/audio_chunk_cache.dart';

void main() {
  late Directory temp;
  late File source;
  late Directory output;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('audio-chunk-cache-');
    source = File('${temp.path}/source.mp4')..writeAsStringSync('source-data');
    output = Directory('${temp.path}/job')..createSync();
    File('${output.path}/chunk_0000.ogg').writeAsBytesSync([1, 2, 3]);
    File('${output.path}/chunk_0001.ogg').writeAsBytesSync([4, 5]);
    await AudioChunkCache.save(
      source: source,
      outputDirectory: output,
      chunkSeconds: 600,
      chunks: [
        File('${output.path}/chunk_0000.ogg'),
        File('${output.path}/chunk_0001.ogg'),
      ],
    );
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('reuses complete chunks when source and split settings match', () async {
    final cached = await AudioChunkCache.loadIfValid(
      source: source,
      outputDirectory: output,
      chunkSeconds: 600,
    );

    expect(cached, isNotNull);
    expect(cached!.map((file) => file.path), [
      '${output.path}/chunk_0000.ogg',
      '${output.path}/chunk_0001.ogg',
    ]);
  });

  test('rejects cache when source size or split duration changes', () async {
    source.writeAsStringSync('different-source-content');
    expect(
      await AudioChunkCache.loadIfValid(
        source: source,
        outputDirectory: output,
        chunkSeconds: 600,
      ),
      isNull,
    );

    // Restore a manifest for the current source, then change the split size.
    await AudioChunkCache.save(
      source: source,
      outputDirectory: output,
      chunkSeconds: 600,
      chunks: [
        File('${output.path}/chunk_0000.ogg'),
        File('${output.path}/chunk_0001.ogg'),
      ],
    );
    expect(
      await AudioChunkCache.loadIfValid(
        source: source,
        outputDirectory: output,
        chunkSeconds: 300,
      ),
      isNull,
    );
  });

  test('rejects incomplete or modified chunk output', () async {
    await File('${output.path}/chunk_0001.ogg').delete();
    expect(
      await AudioChunkCache.loadIfValid(
        source: source,
        outputDirectory: output,
        chunkSeconds: 600,
      ),
      isNull,
    );
  });

  test('rejects cache when an unlisted extra chunk exists', () async {
    File('${output.path}/chunk_0002.ogg').writeAsBytesSync([6, 7]);

    expect(
      await AudioChunkCache.loadIfValid(
        source: source,
        outputDirectory: output,
        chunkSeconds: 600,
      ),
      isNull,
    );
  });

  test('clears stale chunks and manifest before a fresh split', () async {
    await AudioChunkCache.clear(output);
    expect(await File('${output.path}/chunk_0000.ogg').exists(), isFalse);
    expect(await File('${output.path}/chunk_0001.ogg').exists(), isFalse);
    expect(
      await File('${output.path}/.audio_chunks_manifest.json').exists(),
      isFalse,
    );
  });
}
