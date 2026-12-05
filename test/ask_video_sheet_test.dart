import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_media_player/screens/ask_video_sheet.dart';

void main() {
  testWidgets('sends a question, displays timestamp evidence, and seeks', (tester) async {
    double? seekPosition;
    final sentHistory = <Map<String, String>>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskVideoSheet(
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
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ما وظيفة الميتوكوندريا؟');
    await tester.tap(find.byTooltip('إرسال السؤال'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('الميتوكوندريا تنتج الطاقة للخلية.'), findsOneWidget);
    expect(find.textContaining('00:12'), findsOneWidget);
    expect(sentHistory, isEmpty);

    await tester.tap(find.byType(OutlinedButton));
    expect(seekPosition, 12.5);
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
