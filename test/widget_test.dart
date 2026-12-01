import 'package:flutter_test/flutter_test.dart';
import 'package:ai_media_player/models/media_segment.dart';

void main() {
  group('MediaSegment', () {
    test('parses timestamped transcript data', () {
      final segment = MediaSegment.fromJson({
        'id': '1',
        'start': 1.25,
        'end': 3.5,
        'original': 'Hello',
        'translated': 'مرحباً',
      });

      expect(segment.id, '1');
      expect(segment.start, 1.25);
      expect(segment.end, 3.5);
      expect(segment.original, 'Hello');
      expect(segment.translated, 'مرحباً');
    });

    test('accepts numeric timestamps encoded as strings', () {
      final segment = MediaSegment.fromJson({
        'id': 2,
        'start': '4.2',
        'end': '6.8',
        'text': 'Test',
      });

      expect(segment.start, 4.2);
      expect(segment.end, 6.8);
      expect(segment.original, 'Test');
      expect(segment.translated, isEmpty);
    });

    test('serializes the unified segment schema', () {
      const segment = MediaSegment(
        id: '3',
        start: 0,
        end: 2,
        original: 'Source',
        translated: 'الترجمة',
      );

      expect(segment.toJson(), {
        'id': '3',
        'start': 0.0,
        'end': 2.0,
        'original': 'Source',
        'translated': 'الترجمة',
      });
    });
  });
}
