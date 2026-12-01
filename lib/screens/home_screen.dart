import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/media_segment.dart';
import '../services/backend_api.dart';
import '../services/settings_store.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _url = TextEditingController();
  final _search = TextEditingController();
  final _settings = SettingsStore();
  late final Player _player;
  late final VideoController _video;
  late final BackendApi _api;
  List<MediaSegment> _segments = [];
  bool _busy = false;
  bool _showTranslated = true;
  String _title = 'لم يتم اختيار وسائط';
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _video = VideoController(_player);
    _api = BackendApi(_settings);
  }

  @override
  void dispose() {
    _url.dispose();
    _search.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    setState(() { _busy = true; _error = null; });
    try { await task(); } catch (e) { setState(() => _error = e.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _resolve() => _run(() async {
    final data = await _api.resolveUrl(_url.text.trim());
    final stream = (data['stream_url'] ?? data['audio_stream_url'] ?? '').toString();
    if (stream.isEmpty) throw Exception('لم يُرجع الخادم رابط بث صالحاً');
    await _player.open(Media(stream));
    setState(() => _title = (data['title'] ?? 'وسائط عبر الإنترنت').toString());
  });

  Future<void> _transcribeOnline() => _run(() async {
    final rows = await _api.transcribeUrl(_url.text.trim());
    setState(() => _segments = rows);
  });

  Future<void> _pickAndTranscribe() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.audio);
    if (result == null || result.files.single.path == null) return;
    final file = File(result.files.single.path!);
    await _run(() async {
      setState(() => _title = result.files.single.name);
      final rows = await _api.transcribeFile(file);
      setState(() => _segments = rows);
    });
  }

  Future<void> _translate() => _run(() async {
    if (_segments.isEmpty) throw Exception('قم بتفريغ الصوت أولاً');
    final translated = <MediaSegment>[];
    for (var i = 0; i < _segments.length; i += 30) {
      final chunk = _segments.skip(i).take(30).toList();
      translated.addAll(await _api.translate(chunk, 'Arabic'));
    }
    setState(() => _segments = translated);
  });

  Future<void> _export(String format) => _run(() async {
    final text = await _api.export(_segments, format);
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (_) => AlertDialog(
      title: Text('تصدير $format'),
      content: SizedBox(width: 500, child: SingleChildScrollView(child: SelectableText(text))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق'))],
    ));
  });

  @override
  Widget build(BuildContext context) {
    final filtered = _segments.where((s) => ('${s.original} ${s.translated}').toLowerCase().contains(_search.text.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('AI Media Player'), actions: [
        IconButton(tooltip: 'الإعدادات', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(store: _settings))), icon: const Icon(Icons.settings)),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(_title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        AspectRatio(aspectRatio: 16 / 9, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Video(controller: _video, controls: MaterialVideoControls))),
        const SizedBox(height: 12),
        TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط الفيديو أو الصوت', hintText: 'https://...', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: _busy ? null : _resolve, icon: const Icon(Icons.link), label: const Text('فتح الرابط')),
          OutlinedButton.icon(onPressed: _busy ? null : _transcribeOnline, icon: const Icon(Icons.closed_caption), label: const Text('تفريغ الرابط')),
          OutlinedButton.icon(onPressed: _busy ? null : _pickAndTranscribe, icon: const Icon(Icons.audio_file), label: const Text('ملف محلي')),
        ]),
        if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
        const Divider(height: 28),
        Row(children: [
          Expanded(child: Text('النص والتفريغ (${_segments.length})', style: Theme.of(context).textTheme.titleMedium)),
          IconButton(onPressed: _segments.isEmpty ? null : _translate, tooltip: 'ترجمة إلى العربية', icon: const Icon(Icons.translate)),
          PopupMenuButton<String>(enabled: _segments.isNotEmpty, onSelected: _export, itemBuilder: (_) => const [
            PopupMenuItem(value: 'srt', child: Text('تصدير SRT')),
            PopupMenuItem(value: 'vtt', child: Text('تصدير VTT')),
            PopupMenuItem(value: 'txt', child: Text('تصدير TXT')),
          ]),
        ]),
        if (_segments.isNotEmpty) ...[
          TextField(controller: _search, onChanged: (_) => setState(() {}), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث في النص...')),
          SwitchListTile(value: _showTranslated, onChanged: (v) => setState(() => _showTranslated = v), title: const Text('إظهار الترجمة')),
          ...filtered.map((s) => Card(child: ListTile(
            onTap: () => _player.seek(Duration(milliseconds: (s.start * 1000).round())),
            leading: Text(_time(s.start)),
            title: Text(s.original),
            subtitle: _showTranslated && s.translated.isNotEmpty ? Text(s.translated, style: const TextStyle(color: Colors.lightBlueAccent)) : null,
          ))),
        ],
      ]),
    );
  }

  String _time(double seconds) {
    final d = Duration(milliseconds: (seconds * 1000).round());
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
  }
}
