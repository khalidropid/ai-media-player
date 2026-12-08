import 'package:flutter_test/flutter_test.dart';
import 'package:ai_media_player/models/media_segment.dart';
import 'package:ai_media_player/models/translation_rate_limit_exception.dart';
import 'package:ai_media_player/services/translation_batch_runner.dart';

void main() {
  group('TranslationBatchRunner', () {
    test('runs batches concurrently while preserving segment order and timing',
        () async {
      var active = 0;
      var peakActive = 0;
      final progress = <int>[];

      final source = List.generate(
        6,
        (index) => MediaSegment(
          id: '$index',
          start: index * 2.0,
          end: index * 2.0 + 1.5,
          original: 'source-$index',
        ),
      );

      final result = await TranslationBatchRunner.translate(
        segments: source,
        batchSize: 2,
        maxConcurrency: 2,
        translateBatch: (batch) async {
          active++;
          if (active > peakActive) peakActive = active;
          await Future<void>.delayed(
            Duration(milliseconds: batch.first.id == '0' ? 30 : 10),
          );
          active--;
          return batch.reversed
              .map((segment) => segment.copyWith(
                    translated: 'translated-${segment.id}',
                  ))
              .toList();
        },
        onProgress: (completed, total, partial) {
          expect(total, 6);
          progress.add(completed);
        },
      );

      expect(peakActive, 2);
      expect(result.map((segment) => segment.id).toList(),
          source.map((segment) => segment.id).toList());
      expect(result.map((segment) => segment.start).toList(),
          source.map((segment) => segment.start).toList());
      expect(result.map((segment) => segment.end).toList(),
          source.map((segment) => segment.end).toList());
      expect(result.map((segment) => segment.original).toList(),
          source.map((segment) => segment.original).toList());
      expect(result.map((segment) => segment.translated).toList(),
          List.generate(6, (index) => 'translated-$index'));
      expect(progress.last, 6);
    });

    test('propagates a failed batch instead of silently losing segments',
        () async {
      final source = [
        const MediaSegment(
          id: '0', start: 0, end: 1, original: 'hello',
        ),
      ];

      await expectLater(
        TranslationBatchRunner.translate(
          segments: source,
          translateBatch: (_) async => throw StateError('network failed'),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('does not schedule further batches after a batch fails', () async {
      final startedBatches = <String>[];
      final source = List.generate(
        6,
        (index) => MediaSegment(
          id: '$index',
          start: index.toDouble(),
          end: index + 1.0,
          original: 'source-$index',
        ),
      );

      await expectLater(
        TranslationBatchRunner.translate(
          segments: source,
          batchSize: 2,
          maxConcurrency: 2,
          translateBatch: (batch) async {
            startedBatches.add(batch.first.id);
            if (batch.first.id == '0') {
              throw StateError('provider unavailable');
            }
            await Future<void>.delayed(const Duration(milliseconds: 10));
            return batch
                .map((segment) => segment.copyWith(translated: 'ok'))
                .toList();
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(startedBatches, ['0', '2']);
    });

    test('returns an empty list without making a request', () async {
      var called = false;
      final result = await TranslationBatchRunner.translate(
        segments: const [],
        translateBatch: (_) async {
          called = true;
          return const [];
        },
      );

      expect(result, isEmpty);
      expect(called, isFalse);
    });


    test('skips segments already translated and reports total progress', () async {
      final source = [
        const MediaSegment(id: '0', start: 0, end: 1, original: 'a', translated: 'A'),
        const MediaSegment(id: '1', start: 1, end: 2, original: 'b'),
        const MediaSegment(id: '2', start: 2, end: 3, original: 'c', translated: 'C'),
        const MediaSegment(id: '3', start: 3, end: 4, original: 'd'),
      ];
      final requested = <String>[];
      final progress = <int>[];

      final result = await TranslationBatchRunner.translate(
        segments: source,
        batchSize: 1,
        translateBatch: (batch) async {
          requested.addAll(batch.map((segment) => segment.id));
          return batch
              .map((segment) => segment.copyWith(translated: segment.original.toUpperCase()))
              .toList();
        },
        onProgress: (completed, total, partial) {
          expect(total, 4);
          progress.add(completed);
        },
      );

      expect(requested, ['1', '3']);
      expect(result.map((segment) => segment.translated).toList(), ['A', 'B', 'C', 'D']);
      expect(progress.first, 2);
      expect(progress.last, 4);
    });

    test('retries a rate-limited batch and then completes', () async {
      final source = [
        const MediaSegment(id: '0', start: 0, end: 1, original: 'hello'),
      ];
      var attempts = 0;
      final waits = <Duration>[];

      final result = await TranslationBatchRunner.translate(
        segments: source,
        translateBatch: (batch) async {
          attempts++;
          if (attempts == 1) {
            throw const TranslationRateLimitException(
              retryAfter: Duration(milliseconds: 1),
            );
          }
          return batch.map((segment) => segment.copyWith(translated: 'مرحبا')).toList();
        },
        onRetryWait: (wait, attempt) => waits.add(wait),
      );

      expect(attempts, 2);
      expect(waits, [const Duration(milliseconds: 1)]);
      expect(result.single.translated, 'مرحبا');
    });

    test('persists partial progress and leaves failed batches untranslated', () async {
      final source = List.generate(
        3,
        (index) => MediaSegment(
          id: '$index',
          start: index.toDouble(),
          end: index + 1.0,
          original: 'source-$index',
        ),
      );
      final persistedSnapshots = <List<String>>[];

      await expectLater(
        TranslationBatchRunner.translate(
          segments: source,
          batchSize: 1,
          maxConcurrency: 1,
          translateBatch: (batch) async {
            if (batch.single.id == '1') throw StateError('network failed');
            return batch.map((segment) => segment.copyWith(translated: 'translated')).toList();
          },
          onProgress: (completed, total, partial) {
            persistedSnapshots.add(partial.map((segment) => segment.translated).toList());
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(persistedSnapshots, [
        ['', '', ''],
        ['translated', '', ''],
      ]);
    });

  });
}
