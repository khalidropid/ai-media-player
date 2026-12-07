import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ai_media_player/services/ask_video_conversation_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AskVideoConversationStore store;

  setUp(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    store = AskVideoConversationStore(databasePath: inMemoryDatabasePath);
  });

  tearDown(() async {
    await store.close();
  });

  test('saves and restores a conversation with timestamp evidence', () async {
    final messages = <Map<String, dynamic>>[
      {
        'role': 'user',
        'content': 'ما الفكرة الرئيسية؟',
        'evidence': <Map<String, dynamic>>[],
        'abstained': false,
      },
      {
        'role': 'assistant',
        'content': 'الفكرة الرئيسية هي...',
        'evidence': [
          {'start': 12.5, 'quote': 'هذا هو الدليل'},
        ],
        'abstained': false,
      },
    ];

    await store.save(
      source: 'https://example.com/video',
      title: 'Example video',
      messages: messages,
    );

    final restored = await store.load('https://example.com/video');
    expect(restored, hasLength(2));
    expect(restored[0]['content'], 'ما الفكرة الرئيسية؟');
    expect(restored[1]['evidence'][0]['start'], 12.5);
    expect(restored[1]['evidence'][0]['quote'], 'هذا هو الدليل');
  });

  test('keeps conversations isolated by media source', () async {
    await store.save(
      source: 'video-one',
      title: 'Video one',
      messages: [
        {'role': 'user', 'content': 'Question one'},
      ],
    );
    await store.save(
      source: 'video-two',
      title: 'Video two',
      messages: [
        {'role': 'user', 'content': 'Question two'},
      ],
    );

    expect((await store.load('video-one')).single['content'], 'Question one');
    expect((await store.load('video-two')).single['content'], 'Question two');
    expect(await store.load('missing'), isEmpty);
  });

  test('replaces the stored conversation for the same media source', () async {
    await store.save(
      source: 'video-one',
      title: 'Old title',
      messages: [
        {'role': 'user', 'content': 'Old question'},
      ],
    );
    await store.save(
      source: 'video-one',
      title: 'New title',
      messages: [
        {'role': 'user', 'content': 'New question'},
      ],
    );

    final restored = await store.load('video-one');
    expect(restored, hasLength(1));
    expect(restored.single['content'], 'New question');
  });
}
