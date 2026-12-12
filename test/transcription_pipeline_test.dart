import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_media_player/models/media_segment.dart';
import 'package:ai_media_player/services/audio_extractor.dart';
import 'package:ai_media_player/services/transcription_job_store.dart';
import 'package:ai_media_player/services/transcription_pipeline.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late TranscriptionJobStore store;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    temp = await Directory.systemTemp.createTemp('transcription-pipeline-');
    store = TranscriptionJobStore(databasePath: inMemoryDatabasePath);
  });

  tearDown(() async {
    await store.close();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('skips saved chunks after a failure and resumes remaining work', () async {
    final sourceFile = File('${temp.path}/source.mp4')..writeAsStringSync('media');
    final chunks = <AudioChunkFile>[
      AudioChunkFile(index: 0, offsetSeconds: 0, file: sourceFile),
      AudioChunkFile(index: 1, offsetSeconds: 60, file: sourceFile),
      AudioChunkFile(index: 2, offsetSeconds: 120, file: sourceFile),
    ];
    final requested = <int>[];
    var shouldFail = true;

    Future<List<MediaSegment>> transcribe(
      AudioChunkFile chunk,
      String mediaId,
    ) async {
      requested.add(chunk.index);
      if (chunk.index == 1 && shouldFail) {
        throw StateError('temporary network failure');
      }
      return [
        MediaSegment(
          id: '${chunk.index * 100000}',
          start: chunk.offsetSeconds,
          end: chunk.offsetSeconds + 1,
          original: 'chunk-${chunk.index}',
        ),
      ];
    }

    final pipeline = TranscriptionPipeline(
      store: store,
      splitAudio: (_, __, ___) async => chunks,
      transcribeChunk: transcribe,
    );

    await expectLater(
      pipeline.run(
        source: 'media-1',
        sourceFile: sourceFile,
        jobDirectory: temp,
        chunkSeconds: 60,
      ),
      throwsA(isA<StateError>()),
    );
    expect(requested, [0, 1]);
    expect((await store.load('media-1'))!.completedChunks, {0});

    shouldFail = false;
    requested.clear();
    final result = await pipeline.run(
      source: 'media-1',
      sourceFile: sourceFile,
      jobDirectory: temp,
      chunkSeconds: 60,
    );

    expect(requested, [1, 2]);
    expect(result.map((item) => item.original),
        ['chunk-0', 'chunk-1', 'chunk-2']);
    expect((await store.load('media-1'))!.status, 'completed');
  });

  test('cancellation keeps completed chunks and marks job cancelled', () async {
    final sourceFile = File('${temp.path}/source.mp3')..writeAsStringSync('media');
    final chunks = [
      AudioChunkFile(index: 0, offsetSeconds: 0, file: sourceFile),
      AudioChunkFile(index: 1, offsetSeconds: 60, file: sourceFile),
    ];
    final pipeline = TranscriptionPipeline(
      store: store,
      splitAudio: (_, __, ___) async => chunks,
      transcribeChunk: (chunk, _) async => [
        MediaSegment(
          id: '${chunk.index * 100000}',
          start: chunk.offsetSeconds,
          end: chunk.offsetSeconds + 1,
          original: 'done',
        ),
      ],
    );
    var checks = 0;
    await pipeline.run(
      source: 'media-cancel',
      sourceFile: sourceFile,
      jobDirectory: temp,
      chunkSeconds: 60,
      isCancelled: () => checks++ > 0,
    );
    final job = (await store.load('media-cancel'))!;
    expect(job.status, 'cancelled');
    expect(job.completedChunks, {0});
  });
}
