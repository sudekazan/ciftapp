import 'package:ciftapp/core/providers/reactions_provider.dart';
import 'package:ciftapp/core/providers/together_provider.dart';
import 'package:ciftapp/features/together/screens/daily_question_detail_screen.dart';
import 'package:ciftapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_couple_data_store.dart';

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
      await tester.pump();
      await tester.tap(find.byKey(const Key('dq_send')));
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

  testWidgets('revealed answers show reactions and comments as messages', (tester) async {
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_user_name': 'Sude',
      'ciftapp_language': 'tr',
      'ciftapp_mode': 'long_distance',
      'ciftapp_is_paired': true,
      'ciftapp_partner_name': 'Ali',
      'ciftapp_couple_id': 'cpl_1',
      'ciftapp_paired_paywall_shown': true,
    });
    Future<void> pumpFor(int ms) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // The partner's device: answers and later reacts with a comment.
    final cloud = FakeCloud();
    final partner = TogetherProvider(store: FakeCoupleDataStore(cloud, uid: 'b'))..bindCouple('cpl_1', 0);
    final partnerReactions = ReactionsProvider(store: FakeCoupleDataStore(cloud, uid: 'b'))..bindCouple('cpl_1', 0);
    addTearDown(partner.dispose);
    addTearDown(partnerReactions.dispose);

    await tester.pumpWidget(MultiProvider(
      providers: appProviders(store: FakeCoupleDataStore(cloud, uid: 'a')),
      child: const MaterialApp(home: DailyQuestionDetailScreen()),
    ));
    await pumpFor(800);
    partner.submitMyAnswer('Sesin');
    await tester.enterText(find.byType(TextField), 'Gülüşün');
    await tester.pump();
    await tester.tap(find.byKey(const Key('dq_send')));
    await pumpFor(800);
    expect(find.text('Cevaplar açıldı'), findsOneWidget);
    expect(find.text('Sesin'), findsOneWidget);

    final id = partner.todaysQuestion.id;
    partnerReactions.toggleEmoji(ReactionTarget.answer, id, '😍');
    partnerReactions.setComment(ReactionTarget.answer, id, 'Hâlâ ıslağız');
    await pumpFor(400);
    expect(find.text('Ali · yorum'), findsOneWidget);
    expect(find.text('Hâlâ ıslağız'), findsOneWidget);
    // On my answer as a badge and in my own emoji row.
    expect(find.text('😍'), findsNWidgets(2));

    await tester.enterText(find.byType(TextField), 'Kesinlikle');
    await tester.pump();
    await tester.tap(find.byKey(const Key('dq_comment_send')));
    await pumpFor(400);
    expect(find.text('Senin yorumun'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Kesinlikle')).style?.fontSize, 16);
    // One comment each: the field goes away until the comment is removed.
    expect(find.byType(TextField), findsNothing);
  });
}
