import 'dart:io';

import '../../domain/repositories/media_repository.dart';
import '../../models/media_segment.dart';
import '../../services/backend_api.dart';

class BackendMediaRepository implements MediaRepository {
  BackendMediaRepository(this._api);

  final BackendApi _api;

  @override
  String? get lastSourceLanguage => _api.lastSourceLanguage;

  @override
  Future<Map<String, dynamic>> resolveUrl(String url) => _api.resolveUrl(url);

  @override
  Future<List<MediaSegment>> transcribeUrl(String url) =>
      _api.transcribeUrl(url);

  @override
  Future<List<MediaSegment>> transcribeFile(
    File file, {
    void Function(double progress)? onUploadProgress,
  }) =>
      _api.transcribeFile(file, onUploadProgress: onUploadProgress);

  @override
  Future<List<MediaSegment>> transcribeChunk(
    File file, {
    required int chunkIndex,
    required double offsetSeconds,
    required String mediaId,
    void Function(double progress)? onUploadProgress,
  }) =>
      _api.transcribeChunk(
        file,
        chunkIndex: chunkIndex,
        offsetSeconds: offsetSeconds,
        mediaId: mediaId,
        onUploadProgress: onUploadProgress,
      );

  @override
  Future<List<MediaSegment>> translate(
    List<MediaSegment> segments,
    String language, {
    String? sourceLanguage,
  }) =>
      _api.translate(segments, language, sourceLanguage: sourceLanguage);

  @override
  Future<Map<String, dynamic>> askVideo({
    required String mediaId,
    required String question,
    required List<MediaSegment> segments,
    required List<Map<String, String>> history,
  }) =>
      _api.askVideo(
        mediaId: mediaId,
        question: question,
        segments: segments,
        history: history,
      );

  @override
  Future<Map<String, dynamic>> generateLearning({
    required String mediaId,
    required String action,
    required List<MediaSegment> segments,
    String? question,
    String language = 'Arabic',
    String difficulty = 'beginner',
    int questionCount = 5,
    void Function(int completed, int total, String stage)? onProgress,
  }) =>
      _api.generateLearning(
        mediaId: mediaId,
        action: action,
        segments: segments,
        question: question,
        language: language,
        difficulty: difficulty,
        questionCount: questionCount,
        onProgress: onProgress,
      );

  @override
  Future<String> export(List<MediaSegment> segments, String format) =>
      _api.export(segments, format);
}
