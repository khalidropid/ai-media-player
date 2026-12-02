import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_media_player/models/media_segment.dart';
import 'package:ai_media_player/services/transcript_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TranscriptCache cache;

  setUp(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    cache = TranscriptCache(databasePath: inMemoryDatabasePath);
  });

  tearDown(() async {
    await cache.close();
  });

  const segments = [
    MediaSegment(
      id: '1',
      start: 0,
      end: 2.5,
      original: 'Hello',
      translated: 'مرحباً',
    ),
  ];

  group('TranscriptCache SQLite library', () {
    test('saves and restores transcript segments offline', () async {
      await cache.save(
        source: 'https://example.com/video',
        title: 'Example video',
        segments: segments,
      );

      final restored = await cache.load('https://example.com/video');
      expect(restored, isNotNull);
      expect(restored!.single.original, 'Hello');
      expect(restored.single.translated, 'مرحباً');
    });

    test('replaces an existing source instead of duplicating it', () async {
      await cache.save(source: 'local-file', title: 'Old', segments: segments);
      await cache.save(source: 'local-file', title: 'New', segments: segments);

      final entries = await cache.all();
      expect(entries, hasLength(1));
      expect(entries.single.title, 'New');
    });

    test('deletes one cached transcript', () async {
      await cache.save(source: 'one', title: 'One', segments: segments);
      await cache.save(source: 'two', title: 'Two', segments: segments);
      await cache.delete('one');

      expect(await cache.load('one'), isNull);
      expect(await cache.load('two'), isNotNull);
    });

    test('limits saved history to twenty entries', () async {
      for (var i = 0; i < 22; i++) {
        await cache.save(
          source: 'source-$i',
          title: 'Transcript $i',
          segments: segments,
        );
      }

      final entries = await cache.all();
      expect(entries, hasLength(20));
      expect(entries.first.source, 'source-21');
      expect(entries.any((entry) => entry.source == 'source-0'), isFalse);
    });
  });
}
