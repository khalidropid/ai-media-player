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

  Future<void> save({required String baseUrl, required String apiKey}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_baseKey, baseUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    await p.setString(_apiKey, apiKey.trim());
  }
}
