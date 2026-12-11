import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// The default test font draws every glyph as a full square, far wider than
/// on a phone. Loads the app's bundled Plus Jakarta Sans for realistic widths.
Future<void> loadAppFont() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final bytes = ByteData.sublistView(await File('assets/fonts/PlusJakartaSans.ttf').readAsBytes());
  // google_fonts asks for "<Family>_<variant>" first, then "<Family>".
  const weights = ['regular', '100', '200', '300', '500', '600', '700', '800', '900'];
  for (final family in ['PlusJakartaSans', for (final w in weights) 'PlusJakartaSans_$w']) {
    await (FontLoader(family)..addFont(Future.value(bytes))).load();
  }
}
