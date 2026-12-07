import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_media_player/screens/ask_video_sheet.dart';

void main() {
  testWidgets('selecting timestamp seeks and closes the chat sheet', (tester) async {
    double? seekPosition;
    final sentHistory = <Map<String, String>>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: const Text('Player screen'),
          floatingActionButton: Builder(
            builder: (context) => FloatingActionButton(
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AskVideoSheet(
                    title: 'Test video',
                    onAsk: (question, history) async {
                      expect(question, 'ما وظيفة الميتوكوندريا؟');
                      sentHistory.addAll(history);
                      return {
                        'answer': 'الميتوكوندريا تنتج الطاقة للخلية.',
                        'abstained': false,
                        'evidence': [
                          {
                            'start': 12.5,
                            'end': 16.0,
                            'quote': 'الميتوكوندريا تنتج الطاقة.',
                          },
                        ],
                      };
                    },
                    onSeek: (seconds) => seekPosition = seconds,
                  ),
                );
              },
              child: const Icon(Icons.open_in_new),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ما وظيفة الميتوكوندريا؟');
    await tester.tap(find.byTooltip('إرسال السؤال'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('الميتوكوندريا تنتج الطاقة للخلية.'), findsOneWidget);
    expect(find.textContaining('00:12'), findsOneWidget);
    expect(sentHistory, isEmpty);

    await tester.tap(find.byType(OutlinedButton));
    await tester.pumpAndSettle();

    expect(seekPosition, 12.5);
    expect(find.text('Player screen'), findsOneWidget);
    expect(find.text('اسأل عن هذا الفيديو'), findsNothing);
  });


  testWidgets('restores saved chat and includes it in follow-up context', (tester) async {
    List<Map<String, dynamic>>? persistedMessages;
    List<Map<String, String>>? submittedHistory;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskVideoSheet(
            title: 'Test video',
            initialMessages: const [
              {
                'role': 'user',
                'content': 'ما المقصود بالطاقة؟',
                'evidence': <Map<String, dynamic>>[],
                'abstained': false,
              },
              {
                'role': 'assistant',
                'content': 'الطاقة هي القدرة على بذل شغل.',
                'evidence': [
                  {'start': 8.0, 'quote': 'القدرة على بذل شغل'},
                ],
                'abstained': false,
              },
            ],
            onMessagesChanged: (messages) async {
              persistedMessages = messages;
            },
            onAsk: (question, history) async {
              submittedHistory = history;
              return {
                'answer': 'وتظهر الطاقة في صور متعددة.',
                'abstained': false,
                'evidence': [
                  {'start': 18.0, 'quote': 'صور متعددة'},
                ],
              };
            },
            onSeek: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('ما المقصود بالطاقة؟'), findsOneWidget);
    expect(find.text('الطاقة هي القدرة على بذل شغل.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'اذكر أمثلة عليها');
    await tester.tap(find.byTooltip('إرسال السؤال'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(submittedHistory, hasLength(2));
    expect(submittedHistory![0]['content'], 'ما المقصود بالطاقة؟');
    expect(submittedHistory![1]['content'], 'الطاقة هي القدرة على بذل شغل.');
    expect(find.text('وتظهر الطاقة في صور متعددة.'), findsOneWidget);
    expect(persistedMessages, hasLength(4));
    expect(persistedMessages!.last['content'], 'وتظهر الطاقة في صور متعددة.');
  });


  testWidgets('limits submitted context to the latest eight turns', (tester) async {
    final savedMessages = List<Map<String, dynamic>>.generate(
      10,
      (index) => {
        'role': index.isEven ? 'user' : 'assistant',
        'content': 'message-$index',
        'evidence': <Map<String, dynamic>>[],
        'abstained': false,
      },
    );
    List<Map<String, String>>? submittedHistory;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskVideoSheet(
            title: 'Test video',
            initialMessages: savedMessages,
            onAsk: (question, history) async {
              submittedHistory = history;
              return {
                'answer': 'إجابة المتابعة.',
                'abstained': true,
                'evidence': <Map<String, dynamic>>[],
              };
            },
            onSeek: (_) {},
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'تابع الشرح');
    await tester.tap(find.byTooltip('إرسال السؤال'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(submittedHistory, hasLength(8));
    expect(submittedHistory!.first['content'], 'message-2');
    expect(submittedHistory!.last['content'], 'message-9');
  });

  testWidgets('keeps abstention state visible when evidence is insufficient', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskVideoSheet(
            title: 'Test video',
            onAsk: (question, history) async => {
              'answer': 'لا أجد معلومات كافية.',
              'abstained': true,
              'evidence': <Map<String, dynamic>>[],
            },
            onSeek: (_) {},
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ما الموضوع؟');
    await tester.tap(find.byTooltip('إرسال السؤال'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('لا توجد أدلة كافية في التفريغ.'), findsOneWidget);
  });
}
