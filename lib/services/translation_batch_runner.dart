import 'dart:async';

import '../models/media_segment.dart';
import '../models/translation_rate_limit_exception.dart';

typedef SegmentBatchTranslator = Future<List<MediaSegment>> Function(
  List<MediaSegment> batch,
);

typedef TranslationProgressCallback = FutureOr<void> Function(
  int completedSegments,
  int totalSegments,
  List<MediaSegment> partialResults,
);

typedef TranslationRetryCallback = FutureOr<void> Function(
  Duration wait,
  int attempt,
);

class TranslationBatchRunner {
  const TranslationBatchRunner._();

  static Future<List<MediaSegment>> translate({
    required List<MediaSegment> segments,
    required SegmentBatchTranslator translateBatch,
    int batchSize = 10,
    int maxConcurrency = 1,
    int maxRateLimitRetries = 2,
    TranslationProgressCallback? onProgress,
    TranslationRetryCallback? onRetryWait,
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
    if (maxRateLimitRetries < 0) {
      throw ArgumentError.value(
        maxRateLimitRetries,
        'maxRateLimitRetries',
        'Must not be negative',
      );
    }
    if (segments.isEmpty) return <MediaSegment>[];

    final results = List<MediaSegment>.of(segments);
    final indexById = <String, int>{
      for (var index = 0; index < segments.length; index++)
        segments[index].id: index,
    };
    final pending = segments
        .where((segment) => segment.translated.trim().isEmpty)
        .toList(growable: false);
    var completedSegments = segments.length - pending.length;

    if (pending.isEmpty) {
      await onProgress?.call(
        segments.length,
        segments.length,
        List<MediaSegment>.unmodifiable(results),
      );
      return results;
    }

    final batches = <List<MediaSegment>>[];
    for (var start = 0; start < pending.length; start += batchSize) {
      final end = (start + batchSize < pending.length)
          ? start + batchSize
          : pending.length;
      batches.add(pending.sublist(start, end));
    }

    await onProgress?.call(
      completedSegments,
      segments.length,
      List<MediaSegment>.unmodifiable(results),
    );

    var nextBatch = 0;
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
        var attempt = 0;
        while (true) {
          try {
            translatedRows = await translateBatch(batch);
            break;
          } on TranslationRateLimitException catch (error) {
            if (attempt >= maxRateLimitRetries) {
              hasFailed = true;
              rethrow;
            }
            attempt++;
            await onRetryWait?.call(error.retryAfter, attempt);
            await Future<void>.delayed(error.retryAfter);
          } catch (_) {
            hasFailed = true;
            rethrow;
          }
        }

        final translatedById = <String, MediaSegment>{
          for (final row in translatedRows) row.id: row,
        };
        for (final original in batch) {
          final translated = translatedById[original.id];
          if (translated == null || translated.translated.trim().isEmpty) {
            hasFailed = true;
            throw StateError(
              'Translation response omitted segment ${original.id}',
            );
          }
          final index = indexById[original.id]!;
          results[index] = segments[index].copyWith(
            translated: translated.translated,
          );
        }

        completedSegments += batch.length;
        await onProgress?.call(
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
