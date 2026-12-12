import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_media_player/services/settings_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('SettingsStore translation language metadata', () {
    setUp(() { SharedPreferences.setMockInitialValues({}); });
    test('persists target language per media source', () async {
      final store = SettingsStore();
      expect(await store.translationLanguage('/media/lesson.mp4'), isNull);
      await store.saveTranslationLanguage(source: '/media/lesson.mp4', language: 'Arabic');
      expect(await store.translationLanguage('/media/lesson.mp4'), 'Arabic');
      expect(await store.translationLanguage('/media/another.mp4'), isNull);
    });
    test('persists detected source language per media source', () async {
      final store = SettingsStore();
      expect(await store.sourceLanguage('/media/lesson.mp4'), isNull);
      await store.saveSourceLanguage(
        source: '/media/lesson.mp4',
        language: 'en',
      );
      expect(await store.sourceLanguage('/media/lesson.mp4'), 'en');
      expect(await store.sourceLanguage('/media/another.mp4'), isNull);
    });
  });
}