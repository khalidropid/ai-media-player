import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore {
  static const _baseKey = 'backend_url';
  static const _apiKey = 'backend_api_key';
  static const defaultBaseUrl = 'https://ai-media-backend-ifyy.onrender.com';

  Future<String> baseUrl() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString(_baseKey) ?? defaultBaseUrl).replaceAll(RegExp(r'/+$'), '');
  }

  Future<String> apiKey() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_apiKey) ?? '';
  }

  Future<String?> translationLanguage(String source) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('translation_languages');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final value = decoded[source.trim()];
      return value is String && value.isNotEmpty ? value : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> saveTranslationLanguage({
    required String source,
    required String language,
  }) async {
    final key = source.trim();
    if (key.isEmpty || language.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('translation_languages');
    Map<String, dynamic> languages = {};
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) languages = Map<String, dynamic>.from(decoded);
      } on FormatException {
        languages = {};
      }
    }
    languages[key] = language.trim();
    // Bound metadata growth independently of transcript history.
    while (languages.length > 30) {
      languages.remove(languages.keys.first);
    }
    await prefs.setString('translation_languages', jsonEncode(languages));
  }

  Future<String?> sourceLanguage(String source) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('source_languages');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final value = decoded[source.trim()];
      return value is String && value.isNotEmpty ? value : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> saveSourceLanguage({
    required String source,
    required String language,
  }) async {
    final key = source.trim();
    if (key.isEmpty || language.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('source_languages');
    Map<String, dynamic> languages = {};
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) languages = Map<String, dynamic>.from(decoded);
      } on FormatException {
        languages = {};
      }
    }
    languages[key] = language.trim();
    while (languages.length > 30) {
      languages.remove(languages.keys.first);
    }
    await prefs.setString('source_languages', jsonEncode(languages));
  }

  Future<void> save({required String baseUrl, required String apiKey}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_baseKey, baseUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    await p.setString(_apiKey, apiKey.trim());
  }
}
