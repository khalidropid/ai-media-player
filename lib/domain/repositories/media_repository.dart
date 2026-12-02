import 'dart:io';

import '../../models/media_segment.dart';

abstract interface class MediaRepository {
  Future<Map<String, dynamic>> resolveUrl(String url);
  Future<List<MediaSegment>> transcribeUrl(String url);
  Future<List<MediaSegment>> transcribeFile(File file);
  Future<List<MediaSegment>> translate(
    List<MediaSegment> segments,
    String language,
  );
  Future<String> export(List<MediaSegment> segments, String format);
}
