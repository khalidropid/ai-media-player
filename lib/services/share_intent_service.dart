import 'package:flutter/services.dart';

class SharedMediaPayload {
  const SharedMediaPayload({
    this.text = '',
    this.path = '',
    this.mimeType = '',
  });

  final String text;
  final String path;
  final String mimeType;

  factory SharedMediaPayload.fromMap(Map<dynamic, dynamic> map) {
    return SharedMediaPayload(
      text: (map['text'] ?? '').toString(),
      path: (map['path'] ?? '').toString(),
      mimeType: (map['mimeType'] ?? '').toString(),
    );
  }
}

class ShareIntentService {
  static const _method = MethodChannel(
    'com.khalidropid.ai_media_player/share_method',
  );
  static const _events = EventChannel(
    'com.khalidropid.ai_media_player/share_events',
  );

  Stream<SharedMediaPayload> get events => _events
      .receiveBroadcastStream()
      .where((event) => event is Map)
      .map((event) => SharedMediaPayload.fromMap(event as Map));

  Future<SharedMediaPayload?> initial() async {
    final result = await _method.invokeMethod<dynamic>('getInitialShare');
    if (result is Map) return SharedMediaPayload.fromMap(result);
    return null;
  }
}
