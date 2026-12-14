import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../models/media_segment.dart';
import '../models/translation_rate_limit_exception.dart';
import 'settings_store.dart';

class BackendApi {
  BackendApi(this.settings);

  final SettingsStore settings;

  String? lastSourceLanguage;
  final Map<String, Map<String, dynamic>> _learningChunkCache = {};

  Future<Dio> _client() async {
    final base = await settings.baseUrl();
    final key = await settings.apiKey();
    final uri = Uri.tryParse(base);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw Exception('رابط الخادم غير صحيح. استخدم رابطاً يبدأ بـ https://');
    }
    return Dio(
      BaseOptions(
        baseUrl: base,
        connectTimeout: const Duration(seconds: 25),
        receiveTimeout: const Duration(minutes: 8),
        sendTimeout: const Duration(minutes: 8),
        headers: {
          'Accept': 'application/json',
          if (key.isNotEmpty) 'X-API-Key': key,
        },
      ),
    );
  }

  dynamic _payload(dynamic data) {
    var value = data;
    for (var i = 0; i < 2; i++) {
      if (value is Map && value['data'] != null) {
        value = value['data'];
      } else {
        break;
      }
    }
    return value;
  }

  String _serverError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final message = data['detail'] ?? data['message'] ?? data['error'];
        if (message != null) return message.toString();
      }
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return 'انتهت مهلة الاتصال بالخادم';
      }
      if (error.response?.statusCode == 401 ||
          error.response?.statusCode == 403) {
        return 'رفض الخادم الطلب. تحقق من مفتاح API';
      }
      if (error.response?.statusCode == 413) {
        return 'حجم الملف أكبر من الحد المسموح به';
      }
      return 'فشل الاتصال بالخادم (${error.response?.statusCode ?? 'شبكة'})';
    }
    return error.toString();
  }

  Future<bool> health() async {
    try {
      final client = await _client();
      final response = await client.get('/health');
      return response.statusCode == 200;
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  Future<Map<String, dynamic>> resolveUrl(String url) async {
    try {
      final client = await _client();
      final response =
          await client.post('/api/v1/resolve-url', data: {'url': url});
      final payload = _payload(response.data);
      if (payload is! Map) {
        throw Exception('استجابة غير متوقعة من الخادم');
      }
      return Map<String, dynamic>.from(payload);
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  Future<List<MediaSegment>> transcribeUrl(String url) async {
    try {
      final client = await _client();
      // The backend accepts URL transcription as a multipart form field.
      final form = FormData.fromMap({'url': url});
      final response = await client.post('/api/v1/transcribe', data: form);
      return _segments(response.data);
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  Future<List<MediaSegment>> transcribeFile(
    File file, {
    void Function(double progress)? onUploadProgress,
  }) async {
    try {
      final client = await _client();
      final form = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: file.uri.pathSegments.last,
        ),
      });
      final response = await client.post(
        '/api/v1/transcribe',
        data: form,
        onSendProgress: (sent, total) {
          if (total > 0) {
            onUploadProgress?.call((sent / total).clamp(0, 1).toDouble());
          }
        },
      );
      return _segments(response.data);
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  Future<List<MediaSegment>> transcribeChunk(
    File file, {
    required int chunkIndex,
    required double offsetSeconds,
    required String mediaId,
    String? language,
    void Function(double progress)? onUploadProgress,
  }) async {
    try {
      final client = await _client();
      Future<FormData> createForm() async => FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: file.uri.pathSegments.last,
        ),
        'chunk_index': chunkIndex,
        'offset_seconds': offsetSeconds,
        'media_id': mediaId,
        if (language != null && language.isNotEmpty) 'language': language,
      });
      Response<dynamic>? response;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          response = await client.post(
            '/api/v1/transcribe-chunk',
            data: await createForm(),
            onSendProgress: (sent, total) {
              if (total > 0) {
                onUploadProgress?.call((sent / total).clamp(0, 1).toDouble());
              }
            },
          );
          break;
        } on DioException catch (error) {
          final code = error.response?.statusCode;
          final retryable = code == 429 || code == 503 || code == 502;
          if (!retryable || attempt == 2) rethrow;
          final header = error.response?.headers.value('retry-after');
          final retrySeconds = double.tryParse(header ?? '') ??
              (1 << attempt).toDouble();
          final bounded = retrySeconds.clamp(1.0, 60.0);
          await Future<void>.delayed(
            Duration(milliseconds: (bounded * 1000).round()),
          );
        }
      }
      if (response == null) {
        throw Exception('لم تكتمل محاولة تفريغ الجزء الصوتي');
      }
      return _segments(response.data);
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  List<MediaSegment> _segments(dynamic raw) {
    lastSourceLanguage = null;
    final payload = _payload(raw);
    if (payload is Map) {
      final detected = payload['source_lang']?.toString().trim();
      if (detected != null && detected.isNotEmpty) {
        lastSourceLanguage = detected;
      }
    }
    dynamic rows = payload is Map
        ? (payload['segments'] ?? payload['transcript'] ?? payload['items'])
        : payload;
    if (rows is! List) {
      throw Exception('لم يعثر التطبيق على مقاطع التفريغ في استجابة الخادم');
    }
    return rows
        .whereType<Map>()
        .map((row) => MediaSegment.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<List<MediaSegment>> translate(
    List<MediaSegment> segments,
    String language, {
    String? sourceLanguage,
  }) async {
    try {
      final client = await _client();
      final response = await client.post(
        '/api/v1/translate-chunk',
        data: {
          'segments': segments.map((segment) => segment.toJson()).toList(),
          'target_lang': language,
          if (sourceLanguage != null && sourceLanguage.isNotEmpty)
            'source_lang': sourceLanguage,
        },
      );
      final payload = _payload(response.data);
      final rows = payload is Map
          ? (payload['segments'] ?? payload['translations'] ?? payload['items'])
          : payload;
      if (rows is! List) throw Exception('صيغة الترجمة غير متوقعة');

      final translatedById = <String, Map<String, dynamic>>{};
      for (final item in rows.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final id = row['id'];
        if (id != null) translatedById[id.toString()] = row;
      }

      // Match by stable segment ID and never accept timing/text changes from
      // the translation response. This keeps subtitles locked to the source.
      return segments.map((original) {
        final row = translatedById[original.id];
        if (row == null) return original;
        final translated = (row['translated'] ??
                row['translation'] ??
                row['text'] ??
                original.translated)
            .toString();
        return original.copyWith(translated: translated);
      }).toList();
    } on DioException catch (error) {
      if (error.response?.statusCode == 429) {
        final header = error.response?.headers.value('retry-after');
        final detail = error.response?.data is Map
            ? (error.response?.data['detail'] ?? '').toString()
            : '';
        final match = RegExp(
          r'(?:retry after|try again in)\s*(\d+(?:\.\d+)?)\s*s',
          caseSensitive: false,
        ).firstMatch(detail);
        final seconds = double.tryParse(header ?? '') ??
            double.tryParse(match?.group(1) ?? '') ??
            5.0;
        final boundedSeconds = seconds.clamp(0.5, 60.0);
        throw TranslationRateLimitException(
          retryAfter: Duration(
            milliseconds: (boundedSeconds * 1000).round(),
          ),
          message: detail.isEmpty ? 'بلغ الخادم حد طلبات الترجمة مؤقتاً' : detail,
        );
      }
      throw Exception(_serverError(error));
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  Future<Map<String, dynamic>> askVideo({
    required String mediaId,
    required String question,
    required List<MediaSegment> segments,
    required List<Map<String, String>> history,
  }) async {
    try {
      final client = await _client();
      final response = await client.post(
        '/api/v1/ask',
        data: {
          'media_id': mediaId,
          'question': question,
          'segments': segments.map((segment) => segment.toJson()).toList(),
          'history': history,
        },
      );
      final payload = _payload(response.data);
      if (payload is! Map) {
        throw Exception('استجابة غير متوقعة من مساعد الفيديو');
      }
      return Map<String, dynamic>.from(payload);
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  List<List<MediaSegment>> _splitLearningSegments(
    List<MediaSegment> segments,
  ) {
    const maxChunkChars = 18000;
    final chunks = <List<MediaSegment>>[];
    var current = <MediaSegment>[];
    var currentChars = 0;

    for (final segment in segments) {
      final segmentChars = jsonEncode(segment.toJson()).length;
      if (segmentChars > maxChunkChars) {
        throw Exception('يوجد مقطع نصي أطول من الحد المسموح لمعالجته.');
      }
      if (current.isNotEmpty && currentChars + segmentChars > maxChunkChars) {
        chunks.add(List<MediaSegment>.unmodifiable(current));
        final overlap = current.last;
        final overlapChars = jsonEncode(overlap.toJson()).length;
        current = overlapChars + segmentChars <= maxChunkChars
            ? <MediaSegment>[overlap]
            : <MediaSegment>[];
        currentChars = current.isEmpty ? 0 : overlapChars;
      }
      current.add(segment);
      currentChars += segmentChars;
    }
    if (current.isNotEmpty) chunks.add(List<MediaSegment>.unmodifiable(current));
    return chunks;
  }

  Future<Map<String, dynamic>> _learningPost(
    Dio client,
    String path,
    Map<String, dynamic> data,
  ) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await client.post(path, data: data);
        final payload = _payload(response.data);
        if (payload is! Map) {
          throw Exception('استجابة غير متوقعة من وضع التعلّم');
        }
        return Map<String, dynamic>.from(payload);
      } on DioException catch (error) {
        final code = error.response?.statusCode;
        final retryable = code == 429 || code == 502 || code == 503;
        if (!retryable || attempt == 2) rethrow;
        final header = error.response?.headers.value('retry-after');
        final seconds = (double.tryParse(header ?? '') ??
                (2 << attempt).toDouble())
            .clamp(1.0, 60.0);
        await Future<void>.delayed(
          Duration(milliseconds: (seconds * 1000).round()),
        );
      }
    }
    throw Exception('تعذرت معالجة جزء من الدرس بعد عدة محاولات.');
  }

  Future<Map<String, dynamic>> generateLearning({
    required String mediaId,
    required String action,
    required List<MediaSegment> segments,
    String? question,
    String language = 'Arabic',
    String difficulty = 'beginner',
    int questionCount = 5,
    void Function(int completed, int total, String stage)? onProgress,
  }) async {
    try {
      if (segments.isEmpty) throw Exception('لا توجد مقاطع نصية للتعلّم.');
      final client = await _client();
      final chunks = _splitLearningSegments(segments);
      if (chunks.length > 16) {
        throw Exception(
          'هذا الدرس يتجاوز الحد الحالي (16 جزءاً). قسّمه إلى درسين ثم أعد المحاولة.',
        );
      }

      Map<String, dynamic> requestFor(
        List<MediaSegment> rows,
        int count, {
        String? actionOverride,
      }) => {
        'media_id': mediaId,
        'action': actionOverride ?? action,
        'segments': rows.map((segment) => segment.toJson()).toList(),
        if (question != null && question.trim().isNotEmpty)
          'question': question.trim(),
        'language': language,
        'difficulty': difficulty,
        'question_count': count,
      };

      if (chunks.length == 1) {
        onProgress?.call(1, 1, 'تحليل الدرس');
        return await _learningPost(
          client,
          '/api/v1/learning',
          requestFor(chunks.single, questionCount),
        );
      }

      final partials = <Map<String, dynamic>>[];
      final cacheKeys = <String>[];
      onProgress?.call(0, chunks.length + 1, 'تجهيز أجزاء الدرس');
      for (var index = 0; index < chunks.length; index++) {
        final chunk = chunks[index];
        final chunkAction = action == 'explain' ? 'summary' : action;
        final chunkCount = action == 'quiz'
            ? (questionCount / chunks.length).ceil().clamp(1, questionCount).toInt()
            : questionCount;
        final key = jsonEncode({
          'media_id': mediaId,
          'action': chunkAction,
          'question': action == 'explain' ? '' : question?.trim() ?? '',
          'language': language,
          'difficulty': difficulty,
          'question_count': chunkCount,
          'segments': chunk.map((segment) => segment.toJson()).toList(),
        });
        cacheKeys.add(key);
        final cached = _learningChunkCache[key];
        final result = cached ??
            await _learningPost(
              client,
              '/api/v1/learning',
              requestFor(chunk, chunkCount, actionOverride: chunkAction),
            );
        _learningChunkCache[key] = result;
        partials.add(result);
        onProgress?.call(
          index + 1,
          chunks.length + 1,
          'تحليل الجزء ${index + 1} من ${chunks.length}',
        );
      }

      onProgress?.call(
        chunks.length,
        chunks.length + 1,
        'دمج النتائج وإنشاء الدرس النهائي',
      );
      final finalResult = await _learningPost(
        client,
        '/api/v1/learning/synthesize',
        {
          ...requestFor(segments, questionCount),
          'partials': partials,
        },
      );
      for (final key in cacheKeys) {
        _learningChunkCache.remove(key);
      }
      onProgress?.call(
        chunks.length + 1,
        chunks.length + 1,
        'اكتمل إعداد الدرس',
      );
      return finalResult;
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }

  Future<String> export(List<MediaSegment> segments, String format) async {
    try {
      final client = await _client();
      final response = await client.post(
        '/api/v1/export',
        data: {
          'segments': segments.map((segment) => segment.toJson()).toList(),
          'format': format,
        },
      );
      final payload = _payload(response.data);
      if (payload is String) return payload;
      if (payload is Map) {
        return (payload['content'] ??
                payload['text'] ??
                payload['output'] ??
                '')
            .toString();
      }
      throw Exception('لم يُرجع الخادم محتوى صالحاً للتصدير');
    } catch (error) {
      throw Exception(_serverError(error));
    }
  }
}
