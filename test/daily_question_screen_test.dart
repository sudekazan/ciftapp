import 'package:ciftapp/features/together/screens/daily_question_detail_screen.dart';
import 'package:ciftapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  for (final paired in [false, true]) {
    testWidgets('daily question screen answers and opens previous questions (${paired ? 'paired' : 'solo'})',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'ciftapp_setup_completed': true,
        'ciftapp_user_name': 'Sude',
        'ciftapp_language': 'tr',
        'ciftapp_mode': 'long_distance',
        'ciftapp_is_paired': paired,
        'ciftapp_partner_name': 'Ali',
        'ciftapp_paired_paywall_shown': true,
      });
      Future<void> pumpFor(int ms) async {
        for (var i = 0; i < ms ~/ 100; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(MultiProvider(
        providers: appProviders(),
        child: const MaterialApp(home: DailyQuestionDetailScreen()),
      ));
      await pumpFor(800);

      if (paired) expect(find.textContaining('Ali · bekliyor'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Gülüşün');
      await tester.tap(find.text('Cevabı gönder'));
      await pumpFor(600);
      expect(find.text('Gülüşün'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      if (paired) expect(find.text('Ali henüz cevaplamadı'), findsOneWidget);

      await tester.scrollUntilVisible(find.byKey(const Key('dq_archive_row')), 200);
      await tester.tap(find.byKey(const Key('dq_archive_row')));
      await pumpFor(800);
      expect(find.byType(PastQuestionsScreen), findsOneWidget);
      expect(find.text('Cevapladığınız sorular burada birikir.'), findsOneWidget);
    });
  }
}
