import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/backend_media_repository.dart';
import '../domain/repositories/media_repository.dart';
import '../services/ask_video_conversation_store.dart';
import '../services/backend_api.dart';
import '../services/settings_store.dart';
import '../services/transcript_cache.dart';
import '../services/transcription_job_store.dart';

final settingsStoreProvider = Provider<SettingsStore>((ref) {
  return SettingsStore();
});

final transcriptCacheProvider = Provider<TranscriptCache>((ref) {
  final cache = TranscriptCache();
  ref.onDispose(() {
    cache.close();
  });
  return cache;
});

final askVideoConversationStoreProvider =
    Provider<AskVideoConversationStore>((ref) {
  final store = AskVideoConversationStore();
  ref.onDispose(() {
    store.close();
  });
  return store;
});

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  final api = BackendApi(ref.watch(settingsStoreProvider));
  return BackendMediaRepository(api);
});

final transcriptionJobStoreProvider = Provider<TranscriptionJobStore>((ref) {
  final store = TranscriptionJobStore();
  ref.onDispose(() {
    store.close();
  });
  return store;
});
