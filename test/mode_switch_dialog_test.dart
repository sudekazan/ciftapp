import 'package:ciftapp/core/localization/app_localizations.dart';
import 'package:ciftapp/core/theme/app_theme.dart';
import 'package:ciftapp/features/profile/screens/mode_switch_sheet.dart';
import 'package:ciftapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/app_font.dart';

/// The theme makes filled buttons full width, so in the mode confirm dialog
/// "Modu Değiştir" went onto its own row under "Vazgeç". With the app font on
/// a phone both buttons stay in one row.
void main() {
  setUpAll(loadAppFont);

  for (final lang in ['tr', 'en']) {
    testWidgets('mode confirm dialog keeps both buttons in one row ($lang)', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'ciftapp_setup_completed': true,
        'ciftapp_user_name': 'Sude',
        'ciftapp_mode': 'long_distance',
        'ciftapp_is_paired': true,
        'ciftapp_partner_name': 'Ali',
      });
      await tester.pumpWidget(MultiProvider(
        providers: appProviders(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: Locale(lang),
          supportedLocales: const [Locale('tr'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: ModeSwitchSheet()),
        ),
      ));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.tap(find.byIcon(Icons.home_rounded));
      await tester.pumpAndSettle();

      final cancel = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextButton));
      final confirm = find.byKey(const Key('mode_confirm_btn'));
      expect(cancel, findsOneWidget);
      expect(confirm, findsOneWidget);
      expect(find.text(lang == 'tr' ? 'Modu Değiştir' : 'Change Mode'), findsOneWidget);
      expect(tester.getCenter(cancel).dy, tester.getCenter(confirm).dy);
      expect(tester.getRect(cancel).right, lessThanOrEqualTo(tester.getRect(confirm).left));
    });
  }
}
