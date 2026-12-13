import 'package:flutter_test/flutter_test.dart';
import 'package:ai_media_player/models/media_segment.dart';
import 'package:ai_media_player/services/subtitle_synchronizer.dart';

void main() {
  group('SubtitleSynchronizer', () {
    final segments = [
      const MediaSegment(
        id: 'a', start: 0, end: 2, original: 'first',
      ),
      const MediaSegment(
        id: 'b', start: 2, end: 4.5, original: 'second',
      ),
      const MediaSegment(
        id: 'c', start: 6, end: 8, original: 'third',
      ),
    ];

    test('finds the active segment at the requested playback position', () {
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          segments, const Duration(milliseconds: 1250),
        )?.id,
        'a',
      );
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          segments, const Duration(milliseconds: 3250),
        )?.id,
        'b',
      );
    });

    test('uses half-open intervals at adjacent segment boundaries', () {
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          segments, const Duration(seconds: 2),
        )?.id,
        'b',
      );
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          segments, const Duration(seconds: 4, milliseconds: 500),
        ),
        isNull,
      );
    });

    test('returns null in gaps and outside the transcript range', () {
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          segments, const Duration(seconds: 5),
        ),
        isNull,
      );
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          segments, const Duration(seconds: 9),
        ),
        isNull,
      );
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          segments, Duration.zero,
        )?.id,
        'a',
      );
    });

    test('handles an empty transcript', () {
      expect(
        SubtitleSynchronizer.activeSegmentAt(
          const [], Duration.zero,
        ),
        isNull,
      );
    });
  });
}
