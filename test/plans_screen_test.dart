import 'package:ciftapp/core/localization/app_localizations.dart';
import 'package:ciftapp/features/main_navigation_screen.dart';
import 'package:ciftapp/features/plans/screens/plans_screen.dart';
import 'package:ciftapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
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

  test('watchlist pushes open the watchlist tab of plans', () {
    expect(MainNavigationScreen.tabForNotification('watchlist'), 2);
    expect(MainNavigationScreen.plansTabForNotification('watchlist'), PlansScreen.watchlistTab);
    expect(MainNavigationScreen.plansTabForNotification('task_done'), PlansScreen.tasksTab);
    expect(MainNavigationScreen.plansTabForNotification('memory'), isNull);
  });
}
