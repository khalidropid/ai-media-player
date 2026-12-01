import 'dart:io';
import 'package:dio/dio.dart';
import '../models/media_segment.dart';
import 'settings_store.dart';

class BackendApi {
  BackendApi(this.settings);
  final SettingsStore settings;

  Future<Dio> _client() async {
    final base = await settings.baseUrl();
    final key = await settings.apiKey();
    return Dio(BaseOptions(
      baseUrl: base,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(minutes: 5),
      sendTimeout: const Duration(minutes: 5),
      headers: {if (key.isNotEmpty) 'X-API-Key': key},
    ));
  }

  dynamic _payload(dynamic data) {
    if (data is Map && data['data'] is Map) return data['data'];
    return data;
  }

  Future<bool> health() async {
    final d = await _client();
    final r = await d.get('/health');
    return r.statusCode == 200;
  }

  Future<Map<String, dynamic>> resolveUrl(String url) async {
    final d = await _client();
    final r = await d.post('/api/v1/resolve-url', data: {'url': url});
    final p = _payload(r.data);
    if (p is! Map) throw Exception('استجابة غير متوقعة من الخادم');
    return Map<String, dynamic>.from(p);
  }

  Future<List<MediaSegment>> transcribeUrl(String url) async {
    final d = await _client();
    final r = await d.post('/api/v1/transcribe', data: {'url': url});
    return _segments(r.data);
  }

  Future<List<MediaSegment>> transcribeFile(File file) async {
    final d = await _client();
    final form = FormData.fromMap({'file': await MultipartFile.fromFile(file.path, filename: file.uri.pathSegments.last)});
    final r = await d.post('/api/v1/transcribe', data: form);
    return _segments(r.data);
  }

  List<MediaSegment> _segments(dynamic raw) {
    final p = _payload(raw);
    dynamic rows = p is Map ? (p['segments'] ?? p['transcript'] ?? p['items']) : p;
    if (rows is! List) throw Exception('لم يعثر التطبيق على segments في استجابة التفريغ');
    return rows.whereType<Map>().map((e) => MediaSegment.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<List<MediaSegment>> translate(List<MediaSegment> segments, String language) async {
    final d = await _client();
    final r = await d.post('/api/v1/translate-chunk', data: {
      'segments': segments.map((e) => e.toJson()).toList(),
      'target_lang': language,
    });
    final p = _payload(r.data);
    final rows = p is Map ? (p['segments'] ?? p['translations']) : p;
    if (rows is! List) throw Exception('صيغة الترجمة غير متوقعة');
    return rows.whereType<Map>().map((e) => MediaSegment.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<String> export(List<MediaSegment> segments, String format) async {
    final d = await _client();
    final r = await d.post('/api/v1/export', data: {
      'segments': segments.map((e) => e.toJson()).toList(),
      'format': format,
    });
    final p = _payload(r.data);
    if (p is String) return p;
    if (p is Map) return (p['content'] ?? p['text'] ?? p['output'] ?? '').toString();
    return r.data.toString();
  }
}
