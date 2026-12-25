import 'package:ciftapp/core/providers/reactions_provider.dart';
import 'package:ciftapp/core/theme/app_theme.dart';
import 'package:ciftapp/core/widgets/dialog_actions.dart';
import 'package:ciftapp/core/widgets/reaction_bar.dart';
import 'package:ciftapp/features/home/widgets/countdown_hero_card.dart';
import 'package:ciftapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/app_font.dart';
import 'fakes/fake_couple_data_store.dart';

/// With a "remove" button among the actions, three buttons did not fit in one
/// row on a phone and the dialog stacked them. The theme also made the filled
/// save button full width, which stacked it too. With the app theme and font
/// cancel and save stay side by side.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await loadAppFont();
  });

  void phoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  void expectSameRow(WidgetTester tester, Finder a, Finder b) {
    expect(tester.getCenter(a).dy, tester.getCenter(b).dy);
  }

  testWidgets('reunion dialog keeps cancel and save in one row', (tester) async {
    phoneSize(tester);
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_user_name': 'Sude',
      'ciftapp_language': 'tr',
      'ciftapp_mode': 'long_distance',
      'ciftapp_is_paired': true,
      'ciftapp_partner_name': 'Ali',
      'ciftapp_reunion_date': DateTime.now().add(const Duration(days: 10)).toIso8601String(),
      'ciftapp_reunion_loc': 'İstanbul',
    });
    await tester.pumpWidget(MultiProvider(
      providers: appProviders(),
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: SingleChildScrollView(child: CountdownHeroCard())),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.tap(find.byTooltip('Buluşma Tarihini Değiştir').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reunion_date')), findsOneWidget);
    expect(find.byKey(const Key('reunion_time')), findsOneWidget);
    expect(find.byKey(const Key('reunion_remove')), findsOneWidget);
    expectSameRow(tester, find.text('Vazgeç'), find.text('Kaydet'));
  });

  testWidgets('comment dialog keeps cancel and save in one row', (tester) async {
    phoneSize(tester);
    SharedPreferences.setMockInitialValues({'ciftapp_language': 'tr'});
    final reactions = ReactionsProvider(store: FakeCoupleDataStore(FakeCloud(), uid: 'a'));
    addTearDown(reactions.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: appProviders(),
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => ReactionBar.editComment(context, reactions, ReactionTarget.answer, 'q1', 'Kesinlikle'),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reaction_comment_remove')), findsOneWidget);
    expectSameRow(tester, find.text('Vazgeç'), find.text('Kaydet'));
  });

  // A long main label, or larger system text, used to stack the buttons with
  // "Vazgeç" on top. They now stay in one row and the label wraps instead.
  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('long label at text scale $scale stays in one row', (tester) async {
      tester.view.physicalSize = const Size(1125, 2436); // 375 pt wide
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Başlık'),
                actions: dialogActions([
                  TextButton(onPressed: () {}, child: const Text('Vazgeç')),
                  ElevatedButton(
                    style: AppTheme.dialogButtonStyle(),
                    onPressed: () {},
                    child: const Text('Sil ve temiz başla'),
                  ),
                ]),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final cancel = find.widgetWithText(TextButton, 'Vazgeç');
      final save = find.widgetWithText(ElevatedButton, 'Sil ve temiz başla');
      expectSameRow(tester, cancel, save);
      expect(tester.getRect(cancel).right, lessThan(tester.getRect(save).left));
    });
  }
}
