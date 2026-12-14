import 'package:material_ui/material_ui.dart';

import '../models/media_segment.dart';

typedef LearningGenerate = Future<Map<String, dynamic>> Function(
  String action,
  String question,
  String difficulty,
  void Function(int completed, int total, String stage)? onProgress,
);

class LearningModeSheet extends StatefulWidget {
  const LearningModeSheet({
    super.key,
    required this.title,
    required this.segments,
    required this.onGenerate,
    required this.onSeek,
  });

  final String title;
  final List<MediaSegment> segments;
  final LearningGenerate onGenerate;
  final ValueChanged<double> onSeek;

  @override
  State<LearningModeSheet> createState() => _LearningModeSheetState();
}

class _LearningModeSheetState extends State<LearningModeSheet> {
  String _action = 'summary';
  String _difficulty = 'beginner';
  final _question = TextEditingController();
  Map<String, dynamic>? _result;
  bool _loading = false;
  String? _error;
  int _completedChunks = 0;
  int _totalChunks = 0;
  String? _progressMessage;

  static const _actions = <String, String>{
    'summary': 'ملخص الدرس',
    'explain': 'شرح مفهوم',
    'terms': 'المصطلحات',
    'quiz': 'اختبار',
  };

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_loading || widget.segments.isEmpty) return;
    if (_action == 'explain' && _question.text.trim().length < 2) {
      setState(() => _error = 'اكتب المفهوم الذي تريد شرحه.');
      return;
    }
    setState(() {
      _loading = true;
      _completedChunks = 0;
      _totalChunks = 0;
      _progressMessage = null;
      _error = null;
      _result = null;
    });
    try {
      final result = await widget.onGenerate(
        _action,
        _question.text.trim(),
        _difficulty,
        (completed, total, stage) {
          if (!mounted) return;
          setState(() {
            _completedChunks = completed;
            _totalChunks = total;
            _progressMessage = stage;
          });
        },
      );
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return [];
    return value.whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item)).toList();
  }

  String _time(dynamic value) {
    final seconds = value is num ? value.toDouble() : 0.0;
    final duration = Duration(milliseconds: (seconds * 1000).round());
    final mm = duration.inMinutes.toString().padLeft(2, '0');
    final ss = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return duration.inHours > 0
        ? '${duration.inHours.toString().padLeft(2, '0')}:$mm:$ss'
        : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .9,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Row(
                  children: [
                    const Icon(Icons.school_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('وضع التعلّم',
                              style: Theme.of(context).textTheme.titleLarge),
                          Text(widget.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('ماذا تريد أن تتعلّم؟',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _actions.entries.map((entry) => ChoiceChip(
                        label: Text(entry.value),
                        selected: _action == entry.key,
                        onSelected: _loading
                            ? null
                            : (_) => setState(() {
                                  _action = entry.key;
                                  _result = null;
                                }),
                      )).toList(),
                    ),
                    if (_action == 'explain') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _question,
                        decoration: const InputDecoration(
                          labelText: 'المفهوم المطلوب شرحه',
                          hintText: 'مثلاً: Neural Networks',
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _difficulty,
                      decoration: const InputDecoration(labelText: 'مستوى الشرح'),
                      items: const [
                        DropdownMenuItem(value: 'beginner', child: Text('مبتدئ')),
                        DropdownMenuItem(value: 'intermediate', child: Text('متوسط')),
                        DropdownMenuItem(value: 'advanced', child: Text('متقدم')),
                      ],
                      onChanged: _loading
                          ? null
                          : (value) {
                              if (value != null) setState(() => _difficulty = value);
                            },
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _loading ? null : _generate,
                      icon: _loading
                          ? const SizedBox(
                              width: 18, height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.auto_awesome),
                      label: Text(_loading && _totalChunks > 1
                          ? 'جارٍ تحليل $_completedChunks من $_totalChunks...'
                          : _loading ? 'جارٍ إعداد المحتوى...' : 'ابدأ التعلّم'),
                    ),
                    if (_loading && _totalChunks > 1) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(_progressMessage ?? 'جارٍ تحليل أجزاء الدرس'),
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: _totalChunks == 0
                            ? null
                            : _completedChunks / _totalChunks,
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                    if (result != null) ...[
                      const SizedBox(height: 20),
                      Text((result['title'] ?? 'نتيجة التعلّم').toString(),
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text((result['summary'] ?? '').toString()),
                      ..._buildPoints(result['key_points']),
                      ..._buildTerms(result['terms']),
                      ..._buildQuestions(result['questions']),
                      ..._buildEvidence(result['evidence']),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPoints(dynamic value) {
    final points = value is List ? value : const [];
    if (points.isEmpty) return [];
    return [
      const SizedBox(height: 16),
      Text('النقاط الرئيسية',
          style: Theme.of(context).textTheme.titleMedium),
      ...points.map((point) => ListTile(
        dense: true,
        leading: const Icon(Icons.check_circle_outline, size: 20),
        title: Text(point.toString()),
      )),
    ];
  }

  List<Widget> _buildTerms(dynamic value) {
    final terms = _maps(value);
    if (terms.isEmpty) return [];
    return [
      const SizedBox(height: 12),
      Text('المصطلحات المهمة',
          style: Theme.of(context).textTheme.titleMedium),
      ...terms.map((term) => Card(
        child: ListTile(
          title: Text((term['term'] ?? '').toString(),
              style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text((term['definition'] ?? '').toString()),
        ),
      )),
    ];
  }

  List<Widget> _buildQuestions(dynamic value) {
    final questions = _maps(value);
    if (questions.isEmpty) return [];
    return [
      const SizedBox(height: 12),
      Text('اختبر فهمك',
          style: Theme.of(context).textTheme.titleMedium),
      ...questions.asMap().entries.map((entry) {
        final question = entry.value;
        final choices = question['choices'] is List
            ? (question['choices'] as List).map((item) => item.toString()).toList()
            : <String>[];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${entry.key + 1}. ${question['question'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                if (choices.isNotEmpty)
                  ...choices.map((choice) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('• $choice'),
                  )),
                const Divider(height: 20),
                Text('الإجابة: ${question['answer'] ?? ''}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    )),
                if ((question['explanation'] ?? '').toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(question['explanation'].toString()),
                  ),
              ],
            ),
          ),
        );
      }),
    ];
  }

  List<Widget> _buildEvidence(dynamic value) {
    final evidence = _maps(value);
    if (evidence.isEmpty) return [];
    return [
      const SizedBox(height: 12),
      Text('ارجع إلى المصدر في الفيديو',
          style: Theme.of(context).textTheme.titleMedium),
      ...evidence.map((item) => ListTile(
        dense: true,
        leading: const Icon(Icons.play_circle_outline),
        title: Text((item['quote'] ?? '').toString(), maxLines: 3,
            overflow: TextOverflow.ellipsis),
        subtitle: Text(_time(item['start'])),
        onTap: () {
          widget.onSeek(item['start'] is num
              ? (item['start'] as num).toDouble()
              : 0);
        },
      )),
    ];
  }
}
