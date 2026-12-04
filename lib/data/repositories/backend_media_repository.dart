import 'dart:io';

import '../../domain/repositories/media_repository.dart';
import '../../models/media_segment.dart';
import '../../services/backend_api.dart';

class BackendMediaRepository implements MediaRepository {
  BackendMediaRepository(this._api);

  final BackendApi _api;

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
  Future<List<MediaSegment>> translate(
    List<MediaSegment> segments,
    String language,
  ) =>
      _api.translate(segments, language);

  @override
  Future<String> export(List<MediaSegment> segments, String format) =>
      _api.export(segments, format);
}
