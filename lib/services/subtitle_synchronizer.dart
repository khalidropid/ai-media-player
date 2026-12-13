import '../models/media_segment.dart';

/// Finds the subtitle covering [position] in a chronologically ordered list.
///
/// Segment intervals are half-open: [start, end). This prevents two adjacent
/// subtitles from being active at the exact transition timestamp.
class SubtitleSynchronizer {
  const SubtitleSynchronizer._();

  static MediaSegment? activeSegmentAt(
    List<MediaSegment> segments,
    Duration position,
  ) {
    if (segments.isEmpty) return null;

    final seconds =
        position.inMicroseconds / Duration.microsecondsPerSecond;
    var low = 0;
    var high = segments.length - 1;

    while (low <= high) {
      final middle = low + ((high - low) >> 1);
      final segment = segments[middle];

      if (seconds < segment.start) {
        high = middle - 1;
      } else if (seconds >= segment.end) {
        low = middle + 1;
      } else {
        return segment;
      }
    }
    return null;
  }
}
