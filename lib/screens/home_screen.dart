import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/media_segment.dart';
import '../providers/app_providers.dart';
import '../domain/repositories/media_repository.dart';
import '../services/audio_extractor.dart';
import '../services/transcription_job_store.dart';
import '../services/transcription_pipeline.dart';
import '../services/translation_batch_runner.dart';
import '../services/ask_video_conversation_store.dart';
import '../services/settings_store.dart';
import '../services/transcript_cache.dart';
import '../services/transcript_export.dart';
import '../services/share_intent_service.dart';
import 'settings_screen.dart';
import 'ask_video_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _url = TextEditingController();
  final _search = TextEditingController();
  late final SettingsStore _settings;
  late final TranscriptCache _cache;
  late final AskVideoConversationStore _askVideoConversations;
  late final TranscriptionJobStore _transcriptionJobs;
  late final MediaRepository _repository;
  late final Player _player;
  late final VideoController _video;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<SharedMediaPayload>? _shareSubscription;
  final _shareIntent = ShareIntentService();

  List<MediaSegment> _segments = [];
  Duration _position = Duration.zero;
  bool _busy = false;
  bool _showOriginal = true;
  bool _showTranslated = true;
  String _title = 'لم يتم اختيار وسائط';
  String _sourceKey = '';
  String _targetLanguage = 'Arabic';
  String? _sourceLanguage;
  String _streamUrl = '';
  bool _downloading = false;
  double? _downloadProgress;
  String? _error;
  String? _busyMessage;
  double? _uploadProgress;
  bool _cancelRequested = false;

  static const _languages = <String, String>{
    'Arabic': 'العربية',
    'English': 'English',
    'French': 'Français',
    'Spanish': 'Español',
    'Turkish': 'Türkçe',
  };

  @override
  void initState() {
    super.initState();
    _settings = ref.read(settingsStoreProvider);
    _cache = ref.read(transcriptCacheProvider);
    _askVideoConversations = ref.read(askVideoConversationStoreProvider);
    _transcriptionJobs = ref.read(transcriptionJobStoreProvider);
    _repository = ref.read(mediaRepositoryProvider);
    _player = Player();
    _video = VideoController(_player);
    _positionSubscription = _player.stream.position.listen((position) {
      if (mounted) setState(() => _position = position);
    });
    _shareSubscription = _shareIntent.events.listen(
      _handleSharedMedia,
      onError: (Object error) {
        if (mounted) setState(() => _error = 'تعذر استقبال المشاركة: $error');
      },
    );
    _shareIntent.initial().then((payload) {
      if (payload != null) _handleSharedMedia(payload);
    }).catchError((Object error) {
      if (mounted) setState(() => _error = 'تعذر قراءة المشاركة: $error');
    });
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _shareSubscription?.cancel();
    _url.dispose();
    _search.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _error = null;
      _busyMessage = null;
      _uploadProgress = null;
    });
    try {
      await task();
    } catch (error) {
      if (mounted) {
        setState(() => _error = _friendlyError(error));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyMessage = null;
          _uploadProgress = null;
        });
      }
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '');
    if (message.contains('SocketException') ||
        message.contains('Connection')) {
      return 'تعذر الاتصال بالخادم. تحقق من الإنترنت ورابط الخادم من الإعدادات.';
    }
    if (message.contains('DioException')) {
      return 'حدث خطأ أثناء الاتصال بالخادم. تحقق من الرابط ومفتاح API ثم أعد المحاولة.';
    }
    return message;
  }

  Future<void> _resolve() => _run(() async {
        final source = _url.text.trim();
        if (source.isEmpty) throw Exception('أدخل رابط الفيديو أو الصوت أولاً');
        final data = await _repository.resolveUrl(source);
        final stream =
            (data['stream_url'] ?? data['audio_stream_url'] ?? '').toString();
        if (stream.isEmpty) throw Exception('لم يُرجع الخادم رابط بث صالحاً');
        await _player.open(Media(stream));
        _streamUrl = stream;
        final title = (data['title'] ?? 'وسائط عبر الإنترنت').toString();
        final cached = await _cache.load(source);
        if (!mounted) return;
        setState(() {
          _sourceKey = source;
          _title = title;
          _segments = cached ?? [];
          _sourceLanguage = null;
        });
      });

  Future<void> _openLocalMedia() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.media);
    if (result == null || result.files.single.path == null) return;
    final file = File(result.files.single.path!);
    await _run(() async {
      await _player.open(Media(file.path));
      final cached = await _cache.load(file.path);
      if (!mounted) return;
      setState(() {
        _streamUrl = '';
        _sourceLanguage = null;
        _sourceKey = file.path;
        _title = result.files.single.name;
        _segments = cached ?? [];
      });
    });
  }

  Future<void> _handleSharedMedia(SharedMediaPayload payload) async {
    if (!mounted) return;
    final raw = payload.path.trim().isNotEmpty
        ? payload.path.trim()
        : payload.text.trim();
    if (raw.isEmpty) return;

    final uri = Uri.tryParse(raw);
    if (uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty) {
      _url.text = raw;
      await _resolve();
      return;
    }

    final localPath = raw.startsWith('file://')
        ? (Uri.tryParse(raw)?.toFilePath() ?? raw)
        : raw;
    if (await File(localPath).exists()) {
      await _run(() async {
        await _player.open(Media(localPath));
        final cached = await _cache.load(localPath);
        if (!mounted) return;
        setState(() {
          _streamUrl = '';
          _sourceLanguage = null;
          _sourceKey = localPath;
          _title = localPath.split(Platform.pathSeparator).last;
          _segments = cached ?? [];
        });
      });
      return;
    }

    final match = RegExp(r'https?://[^\s]+').firstMatch(raw);
    if (match != null) {
      _url.text = match.group(0)!;
      await _resolve();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('المشاركة المستلمة ليست رابطاً أو ملف وسائط مدعوماً')),
      );
    }
  }

  Future<void> _downloadCurrentMedia() => _run(() async {
        if (_streamUrl.isEmpty || _sourceKey.isEmpty) {
          throw Exception('افتح رابط وسائط أولاً قبل حفظه دون إنترنت');
        }
        setState(() {
          _downloading = true;
          _downloadProgress = 0;
        });
        try {
          final item = await _cache.downloadMedia(
            source: _sourceKey,
            title: _title,
            url: _streamUrl,
            onProgress: (received, total) {
              if (mounted && total > 0) {
                setState(() => _downloadProgress = received / total);
              }
            },
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('تم حفظ الوسائط دون إنترنت (${(item.sizeBytes / 1048576).toStringAsFixed(1)} MB)')),
            );
          }
        } finally {
          if (mounted) {
            setState(() {
              _downloading = false;
              _downloadProgress = null;
            });
          }
        }
      });

  Future<void> _showOfflineMedia() async {
    final entries = await _cache.offlineMedia();
    if (!mounted) return;
    if (entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد وسائط محفوظة دون إنترنت')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .65,
          child: ListView(
            children: [
              const ListTile(title: Text('الوسائط المحفوظة دون إنترنت')),
              ...entries.map((item) => ListTile(
                    leading: const Icon(Icons.offline_pin),
                    title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${(item.sizeBytes / 1048576).toStringAsFixed(1)} MB'),
                    onTap: () async {
                      await _player.open(Media(item.localPath));
                      final cached = await _cache.load(item.source);
                      if (mounted) {
                        setState(() {
                          _sourceLanguage = null;
                          _sourceKey = item.source;
                          _title = item.title;
                          _streamUrl = '';
                          _segments = cached ?? [];
                        });
                      }
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                    },
                    trailing: IconButton(
                      tooltip: 'حذف الملف المحفوظ',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await _cache.deleteOfflineMedia(item.source);
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        await _showOfflineMedia();
                      },
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _transcribeOnline() => _run(() async {
        final source = _url.text.trim();
        if (source.isEmpty) throw Exception('أدخل الرابط أولاً');
        final rows = await _repository.transcribeUrl(source);
        _sourceLanguage = _repository.lastSourceLanguage;
        final title = _title == 'لم يتم اختيار وسائط'
            ? 'تفريغ من رابط الإنترنت'
            : _title;
        await _cache.save(source: source, title: title, segments: rows);
        if (mounted) {
          setState(() {
            _sourceKey = source;
            _title = title;
            _segments = rows;
          });
        }
      });

  bool get _isLocalVideo {
    if (_sourceKey.isEmpty || _streamUrl.isNotEmpty) return false;
    final extension = _sourceKey.split('.').last.toLowerCase();
    return const {
      'mp4',
      'm4v',
      'mkv',
      'mov',
      'webm',
      'avi',
      '3gp',
      'mpeg',
      'mpg',
      'ts',
    }.contains(extension);
  }


  String _stableJobKey(String source) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(source)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  Future<List<MediaSegment>> _transcribeFileWithProgress(
    File source, {
    required bool extractVideoAudio,
  }) async {
    if (mounted) {
      setState(() {
        _busyMessage = extractVideoAudio
            ? 'جارٍ استخراج الصوت وتقسيم الفيديو إلى أجزاء...'
            : 'جارٍ تجهيز الصوت وتقسيمه إلى أجزاء...';
        _uploadProgress = null;
      });
    }

    final support = await getApplicationSupportDirectory();
    final jobDirectory = Directory(p.join(
      support.path,
      'transcription_jobs',
      _stableJobKey(_sourceKey.isEmpty ? source.path : _sourceKey),
    ));
    final pipeline = TranscriptionPipeline(
      store: _transcriptionJobs,
      splitAudio: (file, directory, seconds) =>
          AudioExtractor.splitToOpusChunks(
        file,
        outputDirectory: directory,
        chunkSeconds: seconds,
      ),
      transcribeChunk: (chunk, mediaId) => _repository.transcribeChunk(
        chunk.file,
        chunkIndex: chunk.index,
        offsetSeconds: chunk.offsetSeconds,
        mediaId: mediaId,
        onUploadProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _uploadProgress = progress;
            _busyMessage =
                'رفع الجزء ${chunk.index + 1}... ${(progress * 100).round()}%';
          });
        },
      ),
    );

    final sourceKey = _sourceKey.isEmpty ? source.path : _sourceKey;
    _sourceLanguage = null;
    final rows = await pipeline.run(
      source: sourceKey,
      sourceFile: source,
      jobDirectory: jobDirectory,
      chunkSeconds: 600,
      isCancelled: () => _cancelRequested,
      onProgress: (completed, total) {
        if (!mounted) return;
        setState(() {
          _uploadProgress = total == 0 ? 1 : completed / total;
          _busyMessage = _cancelRequested
              ? 'جارٍ إيقاف المهمة بعد حفظ الجزء الحالي...'
              : 'اكتمل تفريغ $completed من $total أجزاء';
        });
      },
    );

    _sourceLanguage ??= _repository.lastSourceLanguage;
    final job = await _transcriptionJobs.load(sourceKey);
    if (job?.status == 'cancelled') {
      if (mounted) {
        setState(() {
          _busyMessage = 'تم إيقاف المهمة مع الاحتفاظ بالتقدم المحفوظ';
          _segments = rows;
        });
      }
      return rows;
    }

    if (job?.isComplete == true) {
      for (final entity in await jobDirectory.list().toList()) {
        if (entity is File) await entity.delete();
      }
    }
    if (mounted) {
      setState(() {
        _busyMessage = 'اكتمل التفريغ، جارٍ تجهيز النص...';
        _uploadProgress = null;
      });
    }
    return rows;
  }

  Future<void> _transcribeCurrentVideo() async {
    final path = _sourceKey;
    if (!_isLocalVideo || !await File(path).exists()) {
      setState(() => _error = 'افتح ملف فيديو من الجهاز أولاً');
      return;
    }

    await _run(() async {
      final file = File(path);
      final rows = await _transcribeFileWithProgress(
        file,
        extractVideoAudio: true,
      );
      if (!mounted) return;
      setState(() {
        _segments = rows;
        _sourceKey = path;
      });
      if (_cancelRequested) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إيقاف التفريغ. يمكنك استئنافه لاحقاً.')),
        );
        return;
      }
      await _cache.save(source: path, title: _title, segments: rows);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتمل تفريغ صوت الفيديو بنجاح')),
      );
    });
  }

  Future<void> _pickAndTranscribe() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.audio);
    if (result == null || result.files.single.path == null) return;
    final file = File(result.files.single.path!);
    await _run(() async {
      final title = result.files.single.name;
      setState(() {
        _sourceKey = file.path;
        _title = title;
      });
      final rows = await _transcribeFileWithProgress(
        file,
        extractVideoAudio: false,
      );
      if (!mounted) return;
      setState(() => _segments = rows);
      if (_cancelRequested) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إيقاف التفريغ. يمكنك استئنافه لاحقاً.')),
        );
        return;
      }
      await _cache.save(source: file.path, title: title, segments: rows);
    });
  }

  Future<void> _translate() => _run(() async {
        if (_segments.isEmpty) throw Exception('قم بتفريغ الصوت أولاً');
        final sourceSegments = List<MediaSegment>.of(_segments);
        final previousLanguage =
            await _settings.translationLanguage(_sourceKey);
        final languageChanged = previousLanguage != _targetLanguage;
        final segmentsForRun = languageChanged
            ? sourceSegments
                .map((segment) => segment.copyWith(translated: ''))
                .toList(growable: false)
            : sourceSegments;
        // Persist the target before starting so an interrupted run can resume
        // only the unfinished segments in the same language after app restart.
        await _settings.saveTranslationLanguage(
          source: _sourceKey,
          language: _targetLanguage,
        );
        final translationWatch = Stopwatch()..start();
        try {
          final translated = await TranslationBatchRunner.translate(
            segments: segmentsForRun,
            translateBatch: (batch) =>
                _repository.translate(
                  batch,
                  _targetLanguage,
                  sourceLanguage: _sourceLanguage,
                ),
            batchSize: 10,
            maxConcurrency: 1,
            onProgress: (completed, total, partialResults) async {
              if (!mounted) return;
              setState(() {
                _segments = partialResults;
                _busyMessage = 'جارٍ ترجمة المقاطع... $completed/$total';
                _uploadProgress = total == 0 ? 1 : completed / total;
              });
              // Persist every completed batch so an interrupted run resumes
              // from the first untranslated segment instead of starting over.
              await _saveCurrentTranscript();
            },
            onRetryWait: (wait, attempt) {
              if (!mounted) return;
              setState(() {
                _busyMessage =
                    'بلغنا حد Groq مؤقتاً؛ إعادة المحاولة بعد ${wait.inSeconds} ثانية (محاولة $attempt)...';
              });
            },
          );
          translationWatch.stop();
          debugPrint(
            'translation_completed elapsed_ms=${translationWatch.elapsedMilliseconds} segments=${translated.length} target_language=$_targetLanguage',
          );
          if (!mounted) return;
          setState(() {
            _segments = translated;
            _busyMessage = 'اكتملت الترجمة';
            _uploadProgress = 1;
          });
          await _saveCurrentTranscript();
        } catch (_) {
          translationWatch.stop();
          debugPrint(
            'translation_failed elapsed_ms=${translationWatch.elapsedMilliseconds} translated_segments=${_segments.where((segment) => segment.translated.isNotEmpty).length}',
          );
          // Keep already completed batches if a later request fails.
          await _saveCurrentTranscript();
          rethrow;
        }
      });


  Future<void> _askAboutVideo() async {
    if (_segments.isEmpty) {
      setState(() => _error = 'فرّغ صوت الفيديو أولاً حتى أتمكن من الإجابة من محتواه.');
      return;
    }
    final conversationKey =
        _sourceKey.trim().isEmpty ? 'title:$_title' : _sourceKey.trim();
    final savedMessages = await _askVideoConversations.load(conversationKey);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => AskVideoSheet(
        title: _title,
        initialMessages: savedMessages,
        onMessagesChanged: (messages) =>
            _askVideoConversations.save(
          source: conversationKey,
          title: _title,
          messages: messages,
        ),
        onAsk: (question, history) => _repository.askVideo(
          mediaId: _sourceKey.isEmpty ? _title : _sourceKey,
          question: question,
          segments: List<MediaSegment>.unmodifiable(_segments),
          history: history,
        ),
        onSeek: (seconds) {
          _player.seek(Duration(milliseconds: (seconds * 1000).round()));
        },
      ),
    );
  }

  Future<void> _saveCurrentTranscript() async {
    if (_sourceKey.isEmpty || _segments.isEmpty) return;
    await _cache.save(
      source: _sourceKey,
      title: _title,
      segments: _segments,
    );
  }

  Future<void> _export(String format) => _run(() async {
        if (_segments.isEmpty) throw Exception('لا يوجد نص لتصديره');
        final text = await _repository.export(_segments, format);
        await TranscriptExport.share(
          content: text,
          format: format,
          title: _title,
        );
      });

  Future<void> _showHistory() async {
    final entries = await _cache.all();
    if (!mounted) return;
    if (entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد تفريغات محفوظة حتى الآن')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .65,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'التفريغات المحفوظة',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await _cache.clear();
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        if (mounted) setState(() => _segments = []);
                      },
                      child: const Text('مسح الكل'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (_, index) {
                    final entry = entries[index];
                    return ListTile(
                      leading: const Icon(Icons.history),
                      title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${entry.segments.length} مقطع • ${entry.savedAt.toLocal()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        setState(() {
                          _sourceLanguage = null;
                          _sourceKey = entry.source;
                          _title = entry.title;
                          _segments = entry.segments;
                          _error = null;
                        });
                        Navigator.pop(sheetContext);
                      },
                      trailing: IconButton(
                        tooltip: 'حذف',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          await _cache.delete(entry.source);
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                          await _showHistory();
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  MediaSegment? get _activeSegment {
    final seconds = _position.inMilliseconds / 1000;
    for (final segment in _segments) {
      if (seconds >= segment.start && seconds <= segment.end) return segment;
    }
    return null;
  }

  Future<void> _seekTo(MediaSegment segment) async {
    await _player.seek(
      Duration(milliseconds: (segment.start * 1000).round()),
    );
  }

  String _time(double seconds) {
    final d = Duration(milliseconds: (seconds * 1000).round());
    String two(int n) => n.toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${two(d.inHours)}:${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
    }
    return '${two(d.inMinutes)}:${two(d.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final filtered = _segments
        .where((segment) =>
            '${segment.original} ${segment.translated}'.toLowerCase().contains(query))
        .toList();
    final active = _activeSegment;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Media Player'),
        actions: [
          IconButton(
            tooltip: 'الوسائط المحفوظة دون إنترنت',
            onPressed: _showOfflineMedia,
            icon: const Icon(Icons.offline_pin),
          ),
          IconButton(
            tooltip: 'التفريغات المحفوظة',
            onPressed: _showHistory,
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'الإعدادات',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SettingsScreen(store: _settings),
              ),
            ),
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Video(
                    controller: _video,
                    controls: MaterialVideoControls,
                  ),
                  if (active != null &&
                      (_showOriginal || _showTranslated))
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 54,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .78),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_showOriginal)
                                  Text(
                                    active.original,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (_showTranslated &&
                                    active.translated.isNotEmpty) ...[
                                  if (_showOriginal) const SizedBox(height: 5),
                                  Text(
                                    active.translated,
                                    textAlign: TextAlign.center,
                                    textDirection: TextDirection.rtl,
                                    style: const TextStyle(
                                      color: Color(0xFFB8D9FF),
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'رابط الفيديو أو الصوت',
              hintText: 'https://...',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.link),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _resolve,
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('فتح الرابط'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _openLocalMedia,
                icon: const Icon(Icons.video_library_outlined),
                label: const Text('فتح ملف'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _transcribeOnline,
                icon: const Icon(Icons.closed_caption),
                label: const Text('تفريغ الرابط'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickAndTranscribe,
                icon: const Icon(Icons.audio_file),
                label: const Text('تفريغ ملف صوتي'),
              ),
              if (_isLocalVideo)
                FilledButton.icon(
                  onPressed: _busy ? null : _transcribeCurrentVideo,
                  icon: const Icon(Icons.subtitles_outlined),
                  label: const Text('تفريغ صوت الفيديو'),
                ),
            ],
          ),
          if (_streamUrl.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy || _downloading ? null : _downloadCurrentMedia,
              icon: const Icon(Icons.download_for_offline_outlined),
              label: Text(_downloading
                  ? 'جارٍ الحفظ دون إنترنت'
                  : 'حفظ الوسائط دون إنترنت'),
            ),
            if (_downloadProgress != null)
              LinearProgressIndicator(value: _downloadProgress),
          ],
          if (_busy)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(_busyMessage ?? 'جارٍ تنفيذ العملية...'),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: _uploadProgress),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _cancelRequested
                          ? null
                          : () => setState(() => _cancelRequested = true),
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: const Text('إيقاف مع حفظ التقدم'),
                    ),
                  ),
                ],
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          const Divider(height: 28),
          Row(
            children: [
              Expanded(
                child: Text(
                  'النص والتفريغ (${_segments.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: _segments.isEmpty || _busy ? null : _translate,
                tooltip: 'ترجمة النص',
                icon: const Icon(Icons.translate),
              ),
              PopupMenuButton<String>(
                enabled: _segments.isNotEmpty && !_busy,
                tooltip: 'تصدير ومشاركة',
                onSelected: _export,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'srt', child: Text('مشاركة SRT')),
                  PopupMenuItem(value: 'vtt', child: Text('مشاركة VTT')),
                  PopupMenuItem(value: 'txt', child: Text('مشاركة TXT')),
                ],
              ),
            ],
          ),
          if (_segments.isNotEmpty) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : _askAboutVideo,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('اسأل عن هذا الفيديو'),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _targetLanguage,
              decoration: const InputDecoration(
                labelText: 'لغة الترجمة',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: _languages.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  )
                  .toList(),
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _targetLanguage = value);
                      }
                    },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  selected: _showOriginal,
                  label: const Text('النص الأصلي'),
                  onSelected: (value) =>
                      setState(() => _showOriginal = value),
                ),
                FilterChip(
                  selected: _showTranslated,
                  label: const Text('الترجمة'),
                  onSelected: (value) =>
                      setState(() => _showTranslated = value),
                ),
              ],
            ),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'ابحث في النص الأصلي أو الترجمة...',
              ),
            ),
            const SizedBox(height: 8),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: Text('لا توجد نتائج مطابقة')),
              ),
            ...filtered.map((segment) {
              final isActive = active?.id == segment.id;
              return Card(
                color: isActive
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                child: ListTile(
                  onTap: () => _seekTo(segment),
                  leading: Text(_time(segment.start)),
                  title: _showOriginal ? Text(segment.original) : null,
                  subtitle: _showTranslated && segment.translated.isNotEmpty
                      ? Text(
                          segment.translated,
                          textDirection: TextDirection.rtl,
                        )
                      : null,
                  trailing: isActive
                      ? const Icon(Icons.volume_up, size: 18)
                      : const Icon(Icons.play_arrow, size: 18),
                ),
              );
            }),
          ] else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'افتح ملفاً أو رابطاً، ثم ابدأ التفريغ لإنشاء نص متزامن مع الوسائط.',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}
