import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

/// Invite links (`yanyana://davet?kod=CFT-XXXXXX`, opened from the invite web
/// page) fill in the partner's code automatically.
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  static final RegExp _codePattern = RegExp(r'^CFT-[A-HJ-NP-Z2-9]{6}$');

  /// Code received but not handled by a screen yet.
  final ValueNotifier<String?> pendingInviteCode = ValueNotifier(null);

  StreamSubscription<Uri>? _sub;

  /// Extracts a valid invite code from [uri], or `null`.
  static String? inviteCodeFrom(Uri uri) {
    if (uri.scheme != 'yanyana' && !uri.path.endsWith('davet.html')) return null;
    final raw = (uri.queryParameters['kod'] ?? uri.queryParameters['code'] ?? '').trim().toUpperCase();
    return _codePattern.hasMatch(raw) ? raw : null;
  }

  Future<void> init() async {
    try {
      final links = AppLinks();
      final initial = await links.getInitialLink();
      if (initial != null) _handle(initial);
      _sub = links.uriLinkStream.listen(_handle, onError: (Object e) => debugPrint('DeepLinkService: $e'));
    } catch (e) {
      debugPrint('DeepLinkService: init error: $e');
    }
  }

  void _handle(Uri uri) {
    final code = inviteCodeFrom(uri);
    if (code != null) pendingInviteCode.value = code;
  }

  /// Returns the pending code and marks it handled.
  String? takeInviteCode() {
    final code = pendingInviteCode.value;
    pendingInviteCode.value = null;
    return code;
  }

  void dispose() => _sub?.cancel();
}
