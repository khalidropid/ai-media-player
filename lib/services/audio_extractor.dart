import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AudioChunkFile {
  const AudioChunkFile({
    required this.index,
    required this.offsetSeconds,
    required this.file,
  });

  final int index;
  final double offsetSeconds;
  final File file;
  /// Split an audio or video source into independently uploadable Opus chunks.
  /// Chunk files live in the caller's persistent job directory so interrupted
  /// jobs can regenerate or reuse them on the next app launch.
  static Future<List<AudioChunkFile>> splitToOpusChunks(
    File source, {
    required Directory outputDirectory,
    int chunkSeconds = 600,
  }) async {
    if (!await source.exists()) {
      throw Exception('ملف الوسائط غير موجود على الجهاز');
    }
    if (chunkSeconds < 60) {
      throw ArgumentError.value(chunkSeconds, 'chunkSeconds', 'Must be >= 60');
    }
    await outputDirectory.create(recursive: true);
    for (final entity in await outputDirectory.list().toList()) {
      if (entity is File && p.basename(entity.path).startsWith('chunk_')) {
        await entity.delete();
      }
    }

    final pattern = p.join(outputDirectory.path, 'chunk_%04d.ogg');
    final session = await FFmpegKit.executeWithArguments([
      '-y',
      '-i', source.path,
      '-map', '0:a:0',
      '-vn',
      '-ac', '1',
      '-ar', '16000',
      '-c:a', 'libopus',
      '-b:a', '32k',
      '-f', 'segment',
      '-segment_time', '$chunkSeconds',
      '-reset_timestamps', '1',
      '-segment_format', 'ogg',
      pattern,
    ]);
    final code = await session.getReturnCode();
    final files = await outputDirectory
        .list()
        .where((entity) => entity is File &&
            RegExp(r'^chunk_\\d{4}\\.ogg
class AudioExtractor {
  /// Extract only the audio stream and convert it to compact mono 16 kHz Opus.
  static Future<File> extractToOpus(File video) async {
    if (!await video.exists()) {
      throw Exception('ملف الفيديو غير موجود على الجهاز');
    }
    final directory = await getTemporaryDirectory();
    final output = File(p.join(
      directory.path,
      'transcription_audio_${DateTime.now().microsecondsSinceEpoch}.ogg',
    ));
    final session = await FFmpegKit.executeWithArguments([
      '-y', '-i', video.path, '-map', '0:a:0', '-vn', '-ac', '1',
      '-ar', '16000', '-c:a', 'libopus', '-b:a', '32k', '-f', 'ogg', output.path,
    ]);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code) ||
        !await output.exists() ||
        await output.length() == 0) {
      final details = await session.getOutput();
      if (await output.exists()) await output.delete();
      throw Exception(
        'تعذر استخراج الصوت من الفيديو. تأكد أن الفيديو يحتوي على مسار صوتي. ${details ?? ''}',
      );
    }
    return output;
  }
}
).hasMatch(p.basename(entity.path)))
        .cast<File>()
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    if (!ReturnCode.isSuccess(code) || files.isEmpty) {
      final details = await session.getOutput();
      for (final file in files) {
        if (await file.exists()) await file.delete();
      }
      throw Exception('تعذر تقسيم الوسائط إلى أجزاء صوتية. ${details ?? ''}');
    }

    for (final file in files) {
      if (await file.length() == 0) {
        throw Exception('نتج جزء صوتي فارغ: ${p.basename(file.path)}');
      }
    }

    return List.generate(
      files.length,
      (index) => AudioChunkFile(
        index: index,
        offsetSeconds: (index * chunkSeconds).toDouble(),
        file: files[index],
      ),
    );
  }

}

class AudioExtractor {
  /// Extract only the audio stream and convert it to compact mono 16 kHz Opus.
  static Future<File> extractToOpus(File video) async {
    if (!await video.exists()) {
      throw Exception('ملف الفيديو غير موجود على الجهاز');
    }
    final directory = await getTemporaryDirectory();
    final output = File(p.join(
      directory.path,
      'transcription_audio_${DateTime.now().microsecondsSinceEpoch}.ogg',
    ));
    final session = await FFmpegKit.executeWithArguments([
      '-y', '-i', video.path, '-map', '0:a:0', '-vn', '-ac', '1',
      '-ar', '16000', '-c:a', 'libopus', '-b:a', '32k', '-f', 'ogg', output.path,
    ]);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code) ||
        !await output.exists() ||
        await output.length() == 0) {
      final details = await session.getOutput();
      if (await output.exists()) await output.delete();
      throw Exception(
        'تعذر استخراج الصوت من الفيديو. تأكد أن الفيديو يحتوي على مسار صوتي. ${details ?? ''}',
      );
    }
    return output;
  }
}
