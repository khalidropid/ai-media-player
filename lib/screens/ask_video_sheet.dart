import 'package:material_ui/material_ui.dart';

typedef AskVideoRequest = Future<Map<String, dynamic>> Function(
  String question,
  List<Map<String, String>> history,
);

class AskVideoSheet extends StatefulWidget {
  const AskVideoSheet({
    super.key,
    required this.title,
    required this.onAsk,
    required this.onSeek,
    this.initialMessages = const [],
    this.onMessagesChanged,
    this.fullScreen = false,
    this.onClose,
  });

  final String title;
  final AskVideoRequest onAsk;
  final ValueChanged<double> onSeek;
  final List<Map<String, dynamic>> initialMessages;
  final Future<void> Function(List<Map<String, dynamic>> messages)?
      onMessagesChanged;
  final bool fullScreen;
  final VoidCallback? onClose;

  @override
  State<AskVideoSheet> createState() => _AskVideoSheetState();
}

class _AskVideoSheetState extends State<AskVideoSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _messages.addAll(
      widget.initialMessages.map(_ChatMessage.fromJson),
    );
    if (_messages.isNotEmpty) _scrollToBottom();
  }

  Future<void> _persistMessages() async {
    final callback = widget.onMessagesChanged;
    if (callback == null) return;
    await callback(_messages.map((message) => message.toJson()).toList());
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final question = _input.text.trim();
    if (question.length < 2 || _sending) return;
    final history = _messages
        .where((message) => message.role == 'user' || message.role == 'assistant')
        .map((message) => <String, String>{
              'role': message.role,
              'content': message.content,
            })
        .toList();
    final requestHistory = history.length > 8
        ? history.sublist(history.length - 8)
        : history;
    setState(() {
      _messages.add(_ChatMessage(role: 'user', content: question));
      _input.clear();
      _sending = true;
      _error = null;
    });
    _scrollToBottom();

    try {
      await _persistMessages();
      final response = await widget.onAsk(question, requestHistory);
      final answer = (response['answer'] ?? '').toString().trim();
      final rawEvidence = response['evidence'];
      final evidence = rawEvidence is List
          ? rawEvidence.whereType<Map>().map((item) {
              return _Evidence(
                start: _number(item['start']),
                quote: (item['quote'] ?? '').toString(),
              );
            }).where((item) => item.quote.isNotEmpty).toList()
          : <_Evidence>[];
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(
          role: 'assistant',
          content: answer.isEmpty ? 'لم أتمكن من إنشاء إجابة.' : answer,
          evidence: evidence,
          abstained: response['abstained'] == true,
        ));
      });
      await _persistMessages();
      _scrollToBottom();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static double _number(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatTime(double seconds) {
    final duration = Duration(milliseconds: (seconds * 1000).round());
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final secs = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$minutes:$secs'
        : '$minutes:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SizedBox(
          height: widget.fullScreen
              ? null
              : MediaQuery.of(context).size.height * .78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'اسأل عن هذا الفيديو',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                          ),
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: widget.onClose ?? () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_messages.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'اسأل عن فكرة أو معلومة وردت في الفيديو. سأعتمد على التفريغ وأعرض لك مواضع الأدلة.',
                    textAlign: TextAlign.center,
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(14),
                  itemCount: _messages.length + (_sending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length) {
                      return const Padding(
                        padding: EdgeInsets.all(12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text('أحلل ما ورد في الفيديو...'),
                          ],
                        ),
                      );
                    }
                    final message = _messages[index];
                    final isUser = message.role == 'user';
                    return Align(
                      alignment: isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 560),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isUser
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SelectableText(message.content),
                            if (message.abstained)
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text(
                                  'لا توجد أدلة كافية في التفريغ.',
                                  style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                                ),
                              ),
                            for (final evidence in message.evidence)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    widget.onSeek(evidence.start);
                                    if (widget.onClose == null) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  icon: const Icon(Icons.play_arrow, size: 18),
                                  label: Text(
                                    '${_formatTime(evidence.start)}  •  ${evidence.quote}',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'اكتب سؤالك عن الفيديو...',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send),
                      tooltip: 'إرسال السؤال',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage({
    required this.role,
    required this.content,
    this.evidence = const [],
    this.abstained = false,
  });

  final String role;
  final String content;
  final List<_Evidence> evidence;
  final bool abstained;

  factory _ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawEvidence = json['evidence'];
    return _ChatMessage(
      role: (json['role'] ?? 'assistant').toString(),
      content: (json['content'] ?? '').toString(),
      evidence: rawEvidence is List
          ? rawEvidence.whereType<Map>().map((item) {
              return _Evidence(
                start: _number(item['start']),
                quote: (item['quote'] ?? '').toString(),
              );
            }).where((item) => item.quote.isNotEmpty).toList()
          : const [],
      abstained: json['abstained'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
        'evidence': evidence
            .map((item) => {
                  'start': item.start,
                  'quote': item.quote,
                })
            .toList(),
        'abstained': abstained,
      };

  static double _number(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
}

class _Evidence {
  const _Evidence({
    required this.start,
    required this.quote,
  });

  final double start;
  final String quote;
}
