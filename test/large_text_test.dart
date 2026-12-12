import 'dart:io';

import 'package:ciftapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opens every tab with large accessibility text (1.5x and 2x) on a 390 pt
/// wide phone; any "RenderFlex overflowed" error fails the test.
///
/// The default test font draws every glyph as a full square, which makes
/// text far wider than on a phone, so Roboto (bundled with the Flutter SDK)
/// is loaded under the app font's family name to get realistic widths.
Future<void> _loadRealFont() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/Users/sude/development/flutter'}/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async => ByteData.sublistView(await File('$dir/$name').readAsBytes());
  // google_fonts asks for "<Family>_<variant>" (e.g. PlusJakartaSans_600)
  // and only then for "<Family>", so register every variant name.
  const variants = ['regular', 'italic', '100', '200', '300', '500', '600', '700', '800', '900'];
  final families = [
    'PlusJakartaSans',
    'Roboto',
    for (final v in variants) 'PlusJakartaSans_$v',
    for (final w in ['100', '200', '300', '500', '600', '700', '800', '900']) 'PlusJakartaSans_${w}italic',
  ];
  for (final family in families) {
    final loader = FontLoader(family)
      ..addFont(read('Roboto-Regular.ttf'))
      ..addFont(read('Roboto-Medium.ttf'))
      ..addFont(read('Roboto-Bold.ttf'))
      ..addFont(read('Roboto-Black.ttf'));
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')..addFont(read('MaterialIcons-Regular.otf'));
  await icons.load();
}

void main() {
  group('large text', () {
    setUpAll(() async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await _loadRealFont();
    });

    for (final scale in [1.5, 2.0]) {
      for (final mode in ['long_distance', 'co_living']) {
        testWidgets('no overflow at ${scale}x text ($mode)', (tester) async {
          tester.view.physicalSize = const Size(390 * 3, 844 * 3);
          tester.view.devicePixelRatio = 3;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          SharedPreferences.setMockInitialValues({
            'ciftapp_setup_completed': true,
            'ciftapp_user_name': 'Sude',
            'ciftapp_language': 'tr',
            'ciftapp_mode': mode,
            'ciftapp_is_paired': true,
            'ciftapp_partner_name': 'Ali',
            'ciftapp_paired_paywall_shown': true,
            'ciftapp_reunion_date': DateTime.now().add(const Duration(days: 12, hours: 5)).toIso8601String(),
            'ciftapp_reunion_loc': 'İstanbul Havalimanı',
          });

          final overflows = <String>[];
          final previous = FlutterError.onError;
          FlutterError.onError = (details) {
            final text = details.exceptionAsString();
            if (text.contains('overflowed')) {
              overflows.add('$text\n${details.informationCollector?.call().take(3).join('\n') ?? ''}');
            } else {
              previous?.call(details);
            }
          };

          Future<void> pumpFor(int ms) async {
            for (var i = 0; i < ms ~/ 100; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          // The binding checks that FlutterError.onError is restored when the
          // test body ends (before tear-downs run), so restore it here.
          try {
            await tester.pumpWidget(MultiProvider(providers: appProviders(), child: const CiftApp()));
            await pumpFor(800);
            for (var tab = 1; tab <= 3; tab++) {
              await tester.tap(find.byKey(Key('nav_$tab')));
              await pumpFor(600);
            }
            await tester.tap(find.byKey(const Key('nav_0')));
            await pumpFor(600);
          } finally {
            FlutterError.onError = previous;
          }

          expect(overflows, isEmpty, reason: overflows.join('\n\n'));
        });
      }
    }
  });
}
