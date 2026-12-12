import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_media_player/models/media_segment.dart';
import 'package:ai_media_player/services/transcription_job_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TranscriptionJobStore store;

  setUp(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    store = TranscriptionJobStore(databasePath: inMemoryDatabasePath);
  });

  tearDown(() async => store.close());

  test('persists completed chunk indices and merged segments', () async {
    await store.prepare(
      source: 'local-video-1',
      sourcePath: '/media/video.mp4',
      sourceSize: 1000,
      chunkSeconds: 600,
    );
    await store.saveChunk(
      source: 'local-video-1',
      chunkIndex: 1,
      segments: const [
        MediaSegment(id: '100000', start: 600, end: 602, original: 'second'),
      ],
    );
    await store.saveChunk(
      source: 'local-video-1',
      chunkIndex: 0,
      segments: const [
        MediaSegment(id: '0', start: 0, end: 2, original: 'first'),
      ],
    );

    final restored = await store.load('local-video-1');
    expect(restored, isNotNull);
    expect(restored!.completedChunks, {0, 1});
    expect(restored.segments.map((item) => item.original), ['first', 'second']);
  });

  test('reuses progress for the same source and resets changed files', () async {
    await store.prepare(
      source: 'local-video-1',
      sourcePath: '/media/video.mp4',
      sourceSize: 1000,
      chunkSeconds: 600,
    );
    await store.saveChunk(
      source: 'local-video-1',
      chunkIndex: 0,
      segments: const [
        MediaSegment(id: '0', start: 0, end: 2, original: 'saved'),
      ],
    );

    final resumed = await store.prepare(
      source: 'local-video-1',
      sourcePath: '/media/video.mp4',
      sourceSize: 1000,
      chunkSeconds: 600,
    );
    expect(resumed.completedChunks, {0});
    expect(resumed.segments.single.original, 'saved');

    final restarted = await store.prepare(
      source: 'local-video-1',
      sourcePath: '/media/video.mp4',
      sourceSize: 2000,
      chunkSeconds: 600,
    );
    expect(restarted.completedChunks, isEmpty);
    expect(restarted.segments, isEmpty);
  });
}
