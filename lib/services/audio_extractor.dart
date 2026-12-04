import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AudioExtractor {
  /// Extract only the audio stream and convert it to compact mono 16 kHz Opus.
  static Future<File> extractToOpus(File video) async {
    if (!await video.exists()) {
      throw Exception('ملف الفيديو غير موجود على الجهاز');
    }
    final directory = await getTemporaryDirectory();
    final output = File(p.join(
      directory.path,
      'transcription_audio_' + DateTime.now().microsecondsSinceEpoch.toString() + '.ogg',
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
        'تعذر استخراج الصوت من الفيديو. تأكد أن الفيديو يحتوي على مسار صوتي. ' +
        (details ?? ''),
      );
    }
    return output;
  }
}
