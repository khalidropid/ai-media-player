import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai_media_player/models/media_segment.dart';
import 'package:ai_media_player/services/backend_api.dart';
import 'package:ai_media_player/services/settings_store.dart';

class _DirectHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // CI runners may define HTTP(S)_PROXY. Keep loopback test traffic local.
    client.findProxy = (_) => 'DIRECT';
    return client;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpServer server;
  late BackendApi api;
  late List<Map<String, dynamic>> learningRequests;
  late List<Map<String, dynamic>> synthesisRequests;
  var failFirstSynthesis = false;
  HttpOverrides? previousOverrides;

  setUp(() async {
    previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _DirectHttpOverrides();
    SharedPreferences.setMockInitialValues({});
    learningRequests = [];
    synthesisRequests = [];
    failFirstSynthesis = false;

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final payload = jsonDecode(body) as Map<String, dynamic>;

      if (request.uri.path == '/api/v1/learning') {
        learningRequests.add(payload);
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'action': payload['action'],
          'title': 'Part',
          'summary': 'Chunk summary',
          'key_points': ['Supported point'],
          'terms': [],
          'questions': [],
          'evidence': [
            {
              'segment_id': (payload['segments'] as List).first['id'],
              'start': 0,
              'end': 1,
              'quote': 'Supported source quote',
            }
          ],
        }));
      } else if (request.uri.path == '/api/v1/learning/synthesize') {
        synthesisRequests.add(payload);
        if (failFirstSynthesis && synthesisRequests.length == 1) {
          request.response.statusCode = 400;
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode({'detail': 'Synthetic failure'}));
        } else {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode({
            'action': payload['action'],
            'title': 'Complete lesson',
            'summary': 'Combined summary',
            'key_points': ['Combined point'],
            'terms': [],
            'questions': [],
            'evidence': [
              {
                'segment_id': 1,
                'start': 0,
                'end': 1,
                'quote': 'Supported source quote',
              }
            ],
          }));
        }
      } else {
        request.response.statusCode = 404;
      }
      await request.response.close();
    });

    await SettingsStore().save(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: '',
    );
    api = BackendApi(SettingsStore());
  });

  tearDown(() async {
    await server.close(force: true);
    HttpOverrides.global = previousOverrides;
  });

  List<MediaSegment> longLesson() => List.generate(
        3,
        (index) => MediaSegment(
          id: '${index + 1}',
          start: index.toDouble(),
          end: index + 1.0,
          original: 'Segment ${index + 1}: ${'x' * 8500}',
        ),
      );

  test('splits long lessons, overlaps adjacent chunks and synthesizes once',
      () async {
    final progress = <String>[];
    final result = await api.generateLearning(
      mediaId: 'long-lesson',
      action: 'summary',
      segments: longLesson(),
      onProgress: (_, __, stage) => progress.add(stage),
    );

    expect(learningRequests, hasLength(2));
    expect(
      (learningRequests[0]['segments'] as List).map((e) => e['id']).toList(),
      ['1', '2'],
    );
    expect(
      (learningRequests[1]['segments'] as List).map((e) => e['id']).toList(),
      ['2', '3'],
    );
    expect(synthesisRequests, hasLength(1));
    expect(synthesisRequests.single['segments'], hasLength(3));
    expect(synthesisRequests.single['partials'], hasLength(2));
    expect(result['title'], 'Complete lesson');
    expect(progress.last, 'اكتمل إعداد الدرس');
  });

  test('reuses completed chunks after synthesis failure on retry', () async {
    failFirstSynthesis = true;

    await expectLater(
      api.generateLearning(
        mediaId: 'retry-lesson',
        action: 'summary',
        segments: longLesson(),
      ),
      throwsException,
    );

    expect(learningRequests, hasLength(2));
    expect(synthesisRequests, hasLength(1));

    final result = await api.generateLearning(
      mediaId: 'retry-lesson',
      action: 'summary',
      segments: longLesson(),
    );

    expect(result['title'], 'Complete lesson');
    expect(learningRequests, hasLength(2));
    expect(synthesisRequests, hasLength(2));
  });

  test('rejects empty lessons before making a network request', () async {
    await expectLater(
      api.generateLearning(
        mediaId: 'empty',
        action: 'summary',
        segments: const [],
      ),
      throwsException,
    );
    expect(learningRequests, isEmpty);
    expect(synthesisRequests, isEmpty);
  });
}
