import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class TranscriptExport {
  static Future<void> share({
    required String content,
    required String format,
    required String title,
  }) async {
    final directory = await getTemporaryDirectory();
    final safeTitle = title
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-\u0600-\u06FF]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final file = File(
      '${directory.path}/${safeTitle.isEmpty ? 'transcript' : safeTitle}.$format',
    );
    await file.writeAsString(content, flush: true);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: _mime(format))],
      text: 'تفريغ بواسطة AI Media Player',
      subject: title,
    );
  }

  static String _mime(String format) => switch (format.toLowerCase()) {
        'srt' => 'application/x-subrip',
        'vtt' => 'text/vtt',
        _ => 'text/plain',
      };
}
