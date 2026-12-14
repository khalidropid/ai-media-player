import 'dart:io';

import '../../models/media_segment.dart';

abstract interface class MediaRepository {
  String? get lastSourceLanguage;
  Future<Map<String, dynamic>> resolveUrl(String url);
  Future<List<MediaSegment>> transcribeUrl(String url);
  Future<List<MediaSegment>> transcribeFile(
    File file, {
    void Function(double progress)? onUploadProgress,
  });
    Future<List<MediaSegment>> transcribeChunk(
    File file, {
    required int chunkIndex,
    required double offsetSeconds,
    required String mediaId,
    void Function(double progress)? onUploadProgress,
  });
Future<List<MediaSegment>> translate(
    List<MediaSegment> segments,
    String language, {
    String? sourceLanguage,
  });
  Future<Map<String, dynamic>> askVideo({
    required String mediaId,
    required String question,
    required List<MediaSegment> segments,
    required List<Map<String, String>> history,
  });
  Future<Map<String, dynamic>> generateLearning({
    required String mediaId,
    required String action,
    required List<MediaSegment> segments,
    String? question,
    String language = 'Arabic',
    String difficulty = 'beginner',
    int questionCount = 5,
    void Function(int completed, int total, String stage)? onProgress,
  });
  Future<String> export(List<MediaSegment> segments, String format);
}
