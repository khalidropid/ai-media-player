import 'package:ai_media_player/models/media_segment.dart';
import 'package:ai_media_player/screens/learning_mode_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Learning Mode renders transcript-grounded summary', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LearningModeSheet(
            title: 'Sample lesson',
            segments: const [
              MediaSegment(
                id: '1',
                start: 12,
                end: 16,
                original: 'Neural networks learn patterns from data.',
              ),
            ],
            onGenerate: (action, question, difficulty, onProgress) async => {
              'action': action,
              'title': 'الشبكات العصبية',
              'summary': 'تتعلم الشبكات العصبية الأنماط من البيانات.',
              'key_points': ['تتعلم الأنماط من البيانات.'],
              'terms': [
                {
                  'term': 'Neural network',
                  'definition': 'نموذج يتعلم الأنماط من البيانات.',
                },
              ],
              'questions': [],
              'evidence': [
                {
                  'segment_id': 1,
                  'start': 12.0,
                  'end': 16.0,
                  'quote': 'Neural networks learn patterns from data.',
                },
              ],
            },
            onSeek: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('ابدأ التعلّم'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('الشبكات العصبية'), findsOneWidget);
    expect(find.text('النقاط الرئيسية'), findsOneWidget);
    expect(find.text('Neural network'), findsOneWidget);

    // Evidence is rendered below the summary and terms in a scrollable list.
    // Scroll it into the lazy ListView viewport before asserting it exists.
    await tester.scrollUntilVisible(
      find.text('ارجع إلى المصدر في الفيديو'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('ارجع إلى المصدر في الفيديو'), findsOneWidget);
    expect(find.text('Neural networks learn patterns from data.'), findsOneWidget);
  });
}
