import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_segment.dart';

class TranscriptCache {
  static const _historyKey = 'transcript_history_v1';
  static const _maxEntries = 20;

  Future<List<CachedTranscript>> all() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((row) => CachedTranscript.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> save({
    required String source,
    required String title,
    required List<MediaSegment> segments,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await all();
    final id = source.trim();
    if (id.isEmpty || segments.isEmpty) return;
    entries.removeWhere((entry) => entry.source == id);
    entries.insert(
      0,
      CachedTranscript(
        source: id,
        title: title,
        savedAt: DateTime.now(),
        segments: List<MediaSegment>.unmodifiable(segments),
      ),
    );
    final bounded = entries.take(_maxEntries).toList();
    await prefs.setString(
      _historyKey,
      jsonEncode(bounded.map((entry) => entry.toJson()).toList()),
    );
  }

  Future<List<MediaSegment>?> load(String source) async {
    for (final entry in await all()) {
      if (entry.source == source) return entry.segments;
    }
    return null;
  }

  Future<void> delete(String source) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await all();
    entries.removeWhere((entry) => entry.source == source);
    await prefs.setString(
      _historyKey,
      jsonEncode(entries.map((entry) => entry.toJson()).toList()),
    );
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }
}

class CachedTranscript {
  const CachedTranscript({
    required this.source,
    required this.title,
    required this.savedAt,
    required this.segments,
  });

  final String source;
  final String title;
  final DateTime savedAt;
  final List<MediaSegment> segments;

  factory CachedTranscript.fromJson(Map<String, dynamic> json) {
    final rows = json['segments'];
    return CachedTranscript(
      source: (json['source'] ?? '').toString(),
      title: (json['title'] ?? 'تفريغ محفوظ').toString(),
      savedAt: DateTime.tryParse((json['savedAt'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      segments: rows is List
          ? rows
              .whereType<Map>()
              .map((row) =>
                  MediaSegment.fromJson(Map<String, dynamic>.from(row)))
              .toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'source': source,
        'title': title,
        'savedAt': savedAt.toIso8601String(),
        'segments': segments.map((segment) => segment.toJson()).toList(),
      };
}
