import 'package:flutter/services.dart';

/// Maximum lengths for free-text fields (no visible counter).
/// Keeps names from overflowing headers, notifications and the widget,
/// and keeps Firestore documents small.
class TextLimits {
  TextLimits._();

  static const int name = 30;
  static const int title = 60;
  static const int place = 80;
  static const int tag = 30;
  static const int longText = 1000;

  static List<TextInputFormatter> max(int length) => [LengthLimitingTextInputFormatter(length)];
}
