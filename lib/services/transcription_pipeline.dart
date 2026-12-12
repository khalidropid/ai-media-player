import 'dart:io';

import '../models/media_segment.dart';
import 'audio_extractor.dart';
import 'transcription_job_store.dart';

typedef AudioChunkSplitter = Future<List<AudioChunkFile>> Function(
  File source,
  Directory outputDirectory,
  int chunkSeconds,
);
typedef AudioChunkTranscriber = Future<List<MediaSegment>> Function(
  AudioChunkFile chunk,
  String mediaId,
);

class TranscriptionPipeline {
  TranscriptionPipeline({
    required this.store,
    required this.splitAudio,
    required this.transcribeChunk,
  });

  final TranscriptionJobStore store;
  final AudioChunkSplitter splitAudio;
  final AudioChunkTranscriber transcribeChunk;

  Future<List<MediaSegment>> run({
    required String source,
    required File sourceFile,
    required Directory jobDirectory,
    int chunkSeconds = 600,
    bool Function()? isCancelled,
    void Function(int completed, int total)? onProgress,
  }) async {
    final job = await store.prepare(
      source: source,
      sourcePath: sourceFile.path,
      sourceSize: await sourceFile.length(),
      chunkSeconds: chunkSeconds,
    );

    try {
      final chunks = await splitAudio(sourceFile, jobDirectory, chunkSeconds);
      if (chunks.isEmpty) throw StateError('No audio chunks were produced.');
      var completed = job.completedChunks.length;
      onProgress?.call(completed, chunks.length);

      for (final chunk in chunks) {
        if (job.completedChunks.contains(chunk.index)) continue;
        if (isCancelled?.call() ?? false) {
          await store.setStatus(source, 'cancelled');
          return (await store.load(source))!.segments;
        }

        final rows = await transcribeChunk(chunk, source);
        await store.saveChunk(
          source: source,
          chunkIndex: chunk.index,
          segments: rows,
        );
        completed++;
        onProgress?.call(completed, chunks.length);
      }

      if (isCancelled?.call() ?? false) {
        await store.setStatus(source, 'cancelled');
        return (await store.load(source))!.segments;
      }
      await store.setStatus(source, 'completed');
      return (await store.load(source))!.segments;
    } catch (error) {
      await store.setStatus(source, 'failed', error: error.toString());
      rethrow;
    }
  }
}
