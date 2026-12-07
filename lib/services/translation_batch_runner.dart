import '../models/media_segment.dart';

typedef SegmentBatchTranslator = Future<List<MediaSegment>> Function(
  List<MediaSegment> batch,
);

typedef TranslationProgressCallback = void Function(
  int completedSegments,
  int totalSegments,
  List<MediaSegment> partialResults,
);

class TranslationBatchRunner {
  const TranslationBatchRunner._();

  static Future<List<MediaSegment>> translate({
    required List<MediaSegment> segments,
    required SegmentBatchTranslator translateBatch,
    int batchSize = 30,
    int maxConcurrency = 2,
    TranslationProgressCallback? onProgress,
  }) async {
    if (batchSize < 1) {
      throw ArgumentError.value(batchSize, 'batchSize', 'Must be positive');
    }
    if (maxConcurrency < 1) {
      throw ArgumentError.value(
        maxConcurrency,
        'maxConcurrency',
        'Must be positive',
      );
    }
    if (segments.isEmpty) return <MediaSegment>[];

    final batches = <List<MediaSegment>>[];
    for (var start = 0; start < segments.length; start += batchSize) {
      final end = (start + batchSize < segments.length)
          ? start + batchSize
          : segments.length;
      batches.add(segments.sublist(start, end));
    }

    final results = List<MediaSegment>.of(segments);
    var nextBatch = 0;
    var completedSegments = 0;
    var hasFailed = false;
    final workerCount = maxConcurrency < batches.length
        ? maxConcurrency
        : batches.length;

    Future<void> worker() async {
      while (!hasFailed) {
        final batchIndex = nextBatch++;
        if (batchIndex >= batches.length) return;

        final batch = batches[batchIndex];
        late final List<MediaSegment> translatedRows;
        try {
          translatedRows = await translateBatch(batch);
        } catch (_) {
          hasFailed = true;
          rethrow;
        }
        final translatedById = <String, MediaSegment>{
          for (final row in translatedRows) row.id: row,
        };

        final firstIndex = batchIndex * batchSize;
        for (var offset = 0; offset < batch.length; offset++) {
          final original = segments[firstIndex + offset];
          final translated = translatedById[original.id];
          if (translated == null || translated.translated.trim().isEmpty) {
            continue;
          }

          // The source transcript remains authoritative for text and timing.
          results[firstIndex + offset] = original.copyWith(
            translated: translated.translated,
          );
        }

        completedSegments += batch.length;
        onProgress?.call(
          completedSegments,
          segments.length,
          List<MediaSegment>.unmodifiable(results),
        );
      }
    }

    await Future.wait(List.generate(workerCount, (_) => worker()));
    return results;
  }
}
