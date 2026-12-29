import 'package:ciftapp/core/localization/app_localizations.dart';
import 'package:ciftapp/features/main_navigation_screen.dart';
import 'package:ciftapp/features/plans/screens/plans_screen.dart';
import 'package:ciftapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pumpPlans(WidgetTester tester, Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_user_name': 'Sude',
      'ciftapp_language': 'tr',
      ...prefs,
    });
    await tester.pumpWidget(MultiProvider(
      providers: appProviders(),
      child: const MaterialApp(
        locale: Locale('tr'),
        supportedLocales: [Locale('tr'), Locale('en')],
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: PlansScreen(),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('an upcoming reunion is shown in the calendar tab', (tester) async {
    final reunion = DateTime.now().add(const Duration(days: 10));
    await pumpPlans(tester, {
      'ciftapp_reunion_date': reunion.toIso8601String(),
      'ciftapp_reunion_loc': 'İzmir',
    });

    expect(find.text('Gelecek Buluşmamız'), findsOneWidget);
    expect(find.text('İzmir'), findsOneWidget);
    // The reunion is edited on the home screen, not deleted from here.
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
  });

  testWidgets('a past reunion is not shown in the calendar tab', (tester) async {
    final reunion = DateTime.now().subtract(const Duration(days: 2));
    await pumpPlans(tester, {
      'ciftapp_reunion_date': reunion.toIso8601String(),
      'ciftapp_reunion_loc': 'İzmir',
    });

    expect(find.text('Gelecek Buluşmamız'), findsNothing);
    expect(find.text('İzmir'), findsNothing);
  });

  testWidgets('the calendar lists birthdays and the anniversary without adding them', (tester) async {
    final now = DateTime.now();
    final soon = DateTime(now.year, now.month, now.day).add(const Duration(days: 5));
    await pumpPlans(tester, {
      'ciftapp_my_birthday': '1998-${soon.month.toString().padLeft(2, '0')}-${soon.day.toString().padLeft(2, '0')}',
      'ciftapp_start_date': DateTime(soon.year - 2, soon.month, soon.day).toIso8601String(),
    });

    expect(find.text('Yaklaşanlar'), findsOneWidget);
    // The list is below the month grid.
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('2. yıl dönümünüz'), 200, scrollable: list);
    await tester.scrollUntilVisible(find.text('Doğum günün'), 200, scrollable: list);
    expect(find.text('Doğum günün'), findsOneWidget);
  });

  testWidgets('tapping a day lists that day; the arrows change the month', (tester) async {
    await pumpPlans(tester, {});
    final today = DateUtils.dateOnly(DateTime.now());

    await tester.tap(find.bySemanticsLabel(DateFormat('d MMMM, EEEE', 'tr').format(today)));
    await tester.pumpAndSettle();
    expect(find.text('Bu güne bir şey eklenmemiş. Sağ alttaki + ile ekleyin.'), findsOneWidget);

    await tester.tap(find.byTooltip('Sonraki ay'));
    await tester.pumpAndSettle();
    final next = DateTime(today.year, today.month + 1);
    expect(find.text(DateFormat('MMMM yyyy', 'tr').format(next)), findsNWidgets(2)); // grid title and list heading
    expect(find.text('Bugün'), findsOneWidget);

    await tester.tap(find.text('Bugün'));
    await tester.pumpAndSettle();
    expect(find.text('Yaklaşanlar'), findsOneWidget);
  });

  testWidgets('the shared watchlist is the fourth plans tab', (tester) async {
    await pumpPlans(tester, {});

    await tester.tap(find.text('Film & Dizi'));
    await tester.pumpAndSettle();
    expect(find.text('İzleme listeniz boş'), findsOneWidget);

    // The add button opens the watchlist dialog on this tab.
    await tester.tap(find.text('Yeni Ekle'));
    await tester.pumpAndSettle();
    expect(find.text('İzleme Listesine Ekle'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Dune');
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Dune'), findsOneWidget);
  });

  testWidgets('a notification can open a plans sub tab', (tester) async {
    await pumpPlans(tester, {});

    PlansScreen.openTab.value = PlansScreen.watchlistTab;
    await tester.pumpAndSettle();
    expect(find.text('İzleme listeniz boş'), findsOneWidget);
    expect(PlansScreen.openTab.value, isNull);
  });

  testWidgets('long distance couples see no tasks or shopping tab', (tester) async {
    await pumpPlans(tester, {'ciftapp_mode': 'long_distance'});

    expect(find.text('Takvim'), findsOneWidget);
    expect(find.text('Film & Dizi'), findsOneWidget);
    expect(find.text('Görevler'), findsNothing);
    expect(find.text('Alışveriş'), findsNothing);

    // A push for a hidden tab leaves the calendar open.
    PlansScreen.openTab.value = PlansScreen.shoppingTab;
    await tester.pumpAndSettle();
    expect(PlansScreen.openTab.value, isNull);
    expect(find.text('İzleme listeniz boş'), findsNothing);
  });

  testWidgets('couples living together see tasks and shopping', (tester) async {
    await pumpPlans(tester, {'ciftapp_mode': 'co_living'});

    expect(find.text('Görevler'), findsOneWidget);
    expect(find.text('Alışveriş'), findsOneWidget);

    PlansScreen.openTab.value = PlansScreen.watchlistTab;
    await tester.pumpAndSettle();
    expect(find.text('İzleme listeniz boş'), findsOneWidget);
  });

  test('watchlist pushes open the watchlist tab of plans', () {
    expect(MainNavigationScreen.tabForNotification('watchlist'), 2);
    expect(MainNavigationScreen.plansTabForNotification('watchlist'), PlansScreen.watchlistTab);
    expect(MainNavigationScreen.plansTabForNotification('task_done'), PlansScreen.tasksTab);
    expect(MainNavigationScreen.plansTabForNotification('memory'), isNull);
  });

  test('question pushes open home, memory pushes the memories tab', () {
    // There is no Together tab: the daily question and games are on home.
    expect(MainNavigationScreen.tabForNotification('daily_question'), 0);
    expect(MainNavigationScreen.tabForNotification('reaction_answer'), 0);
    expect(MainNavigationScreen.tabForNotification('memory'), 3);
    expect(MainNavigationScreen.tabForNotification('countdowns'), 3);
    expect(MainNavigationScreen.tabForNotification('on_this_day'), 3);
  });
}
