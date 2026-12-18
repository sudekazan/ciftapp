import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ciftapp/core/localization/app_localizations.dart';
import 'package:ciftapp/core/providers/app_state_provider.dart';
import 'package:ciftapp/features/auth/screens/initial_setup_screen.dart';
import 'package:ciftapp/features/auth/widgets/invite_partner_sheet.dart';
import 'package:ciftapp/features/main_navigation_screen.dart';
import 'package:ciftapp/features/premium/screens/paywall_screen.dart';
import 'package:ciftapp/main.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('CiftApp smoke test launches successfully', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      MultiProvider(
        providers: appProviders(),
        child: const CiftApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify app name is rendered
    expect(find.textContaining('Yanyana'), findsWidgets);
  });

  testWidgets('InitialSetupScreen follows 4-step sequence: Name -> Start Date -> Mode -> Pairing Space', (WidgetTester tester) async {
    // The first launch follows the device language; these texts are Turkish.
    SharedPreferences.setMockInitialValues({'ciftapp_setup_completed': false, 'ciftapp_language': 'tr'});

    await tester.pumpWidget(
      MultiProvider(
        providers: appProviders(),
        child: const CiftApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Step 1: Verify Name input is present
    expect(find.text('1. Adınız'), findsOneWidget);
    expect(find.text('Seni nasıl çağıralım?'), findsOneWidget);

    // Enter name
    await tester.enterText(find.byType(TextField).first, 'Sude');
    await tester.pumpAndSettle();

    // Tap "Bir Sonraki Adım: Başlangıç Tarihimiz"
    // Step 1 also asks for the birthday (optional), which can push the button down.
    expect(find.text('Doğum tarihin'), findsOneWidget);
    final nextBtnStep1 = find.text('Bir Sonraki Adım: Başlangıç Tarihimiz');
    await tester.ensureVisible(nextBtnStep1);
    await tester.pumpAndSettle();
    await tester.tap(nextBtnStep1);
    await tester.pumpAndSettle();

    // Step 2: Verify Start Date step is active
    expect(find.text('2. Tarihimiz'), findsOneWidget);
    expect(find.text('Birlikte Olmaya Başladığımız Tarih 💍'), findsOneWidget);
    expect(find.textContaining('Gününüz'), findsWidgets);
    expect(find.text('Tanıştığımız gün'), findsOneWidget);

    // Tap "Bir Sonraki Adım: İlişki Modumuz"
    final nextBtnStep2 = find.text('Bir Sonraki Adım: İlişki Modumuz');
    await tester.ensureVisible(nextBtnStep2);
    await tester.pumpAndSettle();
    await tester.tap(nextBtnStep2);
    await tester.pumpAndSettle();

    // Step 3: Verify Mode selection step is active
    expect(find.text('3. Modumuz'), findsOneWidget);
    expect(find.text('Nasıl Bir Birlikteliğiniz Var? 🌍'), findsOneWidget);
    expect(find.text('Uzak Mesafe İlişkisi Yaşıyoruz ✈️'), findsOneWidget);
    expect(find.text('Aynı Evde Birlikte Yaşıyoruz 🏡'), findsOneWidget);

    // Tap "Bir Sonraki Adım: Çift Alanı Kurulumu"
    final nextBtnStep3 = find.text('Bir Sonraki Adım: Çift Alanı Kurulumu');
    await tester.ensureVisible(nextBtnStep3);
    await tester.pumpAndSettle();
    await tester.tap(nextBtnStep3);
    await tester.pumpAndSettle();

    // Step 4: Verify Pairing space step is active
    expect(find.text('4. Çift Alanı'), findsOneWidget);
    expect(find.text('Çift Alanınızı Başlatalım ✨'), findsOneWidget);
  });

  testWidgets('with the partner\'s code, setup skips the date and mode steps', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'ciftapp_setup_completed': false, 'ciftapp_language': 'tr'});
    await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Deniz');
    final codeCard = find.text('Partnerimin Davet Kodu Var 🔑');
    await tester.ensureVisible(codeCard);
    await tester.tap(codeCard);
    await tester.pumpAndSettle();

    final next = find.text('Kodla Devam Et');
    await tester.ensureVisible(next);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();

    // Straight to the last step, shown as step 2 of 2.
    expect(find.text('2. Katıl'), findsOneWidget);
    expect(find.text('2. Tarihimiz'), findsNothing);
    expect(find.text('Çift Alanınızı Başlatalım ✨'), findsOneWidget);

    // Back returns to the name step, not to the skipped ones.
    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    expect(find.text('Seni nasıl çağıralım?'), findsOneWidget);
  });

  // The home screen has live clocks, so pump fixed durations instead of settling.
  Future<void> pumpFor(WidgetTester tester, int ms) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('no paywall is pushed after setup while the user has no partner', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'ciftapp_setup_completed': true, 'ciftapp_user_name': 'Sude'});

    await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
    await pumpFor(tester, 4000);

    expect(find.byType(PaywallScreen), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ciftapp_paired_paywall_shown'), isNull);
  });

  testWidgets('pairing is celebrated first, without a paywall', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_language': 'tr',
      'ciftapp_user_name': 'Sude',
      'ciftapp_is_paired': true,
      'ciftapp_partner_name': 'Ali',
    });

    await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
    await pumpFor(tester, 4000);

    expect(find.text('Eşleştiniz! 🎉'), findsOneWidget);
    expect(find.byType(PaywallScreen), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ciftapp_paired_celebrated_at'), isNotNull);
  });

  testWidgets('a dismissible paywall is shown once on a later visit after pairing', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_language': 'tr',
      'ciftapp_user_name': 'Sude',
      'ciftapp_is_paired': true,
      'ciftapp_partner_name': 'Ali',
      // Celebrated yesterday.
      'ciftapp_paired_celebrated_at': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
    });

    await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
    await pumpFor(tester, 4000);

    expect(find.byType(PaywallScreen), findsOneWidget);
    expect(find.text('Bağlandınız! 🎉 Tek üyelik ikinizi birden Premium yapar.'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await pumpFor(tester, 1000);
    expect(find.byType(PaywallScreen), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ciftapp_paired_paywall_shown'), isTrue);
  });

  testWidgets('users who saw the old post-setup paywall are not asked again', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_user_name': 'Sude',
      'ciftapp_is_paired': true,
      'ciftapp_onboarding_paywall_shown': true,
    });

    await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
    await pumpFor(tester, 4000);

    expect(find.byType(PaywallScreen), findsNothing);
  });

  testWidgets('without a partner the pulse invites instead of spending a free signal', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_language': 'tr',
      'ciftapp_user_name': 'Sude',
      'ciftapp_mode': 'long_distance',
    });

    await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
    await pumpFor(tester, 1000);

    final heart = find.byKey(const Key('pulse_heart'));
    await tester.ensureVisible(heart);
    await tester.tap(heart);
    await pumpFor(tester, 1000);

    expect(find.byType(InvitePartnerSheet), findsOneWidget);
    expect(find.text('Partnerine Gönder'), findsOneWidget);
    final appState = Provider.of<AppStateProvider>(tester.element(find.byType(InvitePartnerSheet)), listen: false);
    expect(appState.pulsesSentToday, 0);
  });

  testWidgets('deleting the account right after setup returns to the setup screen', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'ciftapp_setup_completed': false, 'ciftapp_language': 'tr'});
    final t = AppLocalizations(const Locale('tr'));

    await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
    await tester.pumpAndSettle();

    Future<void> tapText(String key) async {
      final button = find.text(t.text(key));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField).first, 'Sude');
    await tapText('setup_next_date');
    await tapText('setup_next_mode');
    await tapText('setup_next_pairing');
    final consent = find.byType(Checkbox);
    await tester.ensureVisible(consent);
    await tester.tap(consent);
    await tester.pumpAndSettle();
    final start = find.text(t.text('setup_start_btn'));
    await tester.ensureVisible(start);
    await tester.tap(start);
    await pumpFor(tester, 1000);

    expect(find.byType(MainNavigationScreen), findsOneWidget);

    // Same steps as Profile > Delete Account after the account is gone.
    final context = tester.element(find.byType(MainNavigationScreen));
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final nav = Navigator.of(context);
    await appState.deleteAccount();
    nav.popUntil((route) => route.isFirst);
    await pumpFor(tester, 1000);

    expect(appState.hasCompletedSetup, isFalse);
    expect(find.byType(InitialSetupScreen), findsOneWidget);
    expect(find.byType(MainNavigationScreen), findsNothing);
  });
}
