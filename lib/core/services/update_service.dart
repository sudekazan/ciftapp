import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../premium/limits.dart';

enum UpdateStatus { none, optional, required }

/// Tells whether a newer version is in the store.
///
/// The versions come from Remote Config, set by hand after each release:
/// `latest_version_ios` / `latest_version_android` (asks with "Later"),
/// `min_version_ios` / `min_version_android` (older builds must update).
/// Empty values mean "no prompt".
class UpdateService {
  UpdateService._();

  static const appStoreUrl = 'https://apps.apple.com/app/id6825781865';
  static const playStoreUrl = 'https://play.google.com/store/apps/details?id=com.sudekazan.yanyana';

  static String get storeUrl => defaultTargetPlatform == TargetPlatform.iOS ? appStoreUrl : playStoreUrl;

  static Future<UpdateStatus> check() async {
    if (Firebase.apps.isEmpty) return UpdateStatus.none;
    try {
      // Same fetch as the limits; a slow network never holds the app up long.
      await Limits.loadRemote().timeout(const Duration(seconds: 4), onTimeout: () {});
      final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      final rc = FirebaseRemoteConfig.instance;
      final info = await PackageInfo.fromPlatform();
      return statusFor(
        current: info.version,
        latest: rc.getString('latest_version_$platform'),
        minimum: rc.getString('min_version_$platform'),
      );
    } catch (e) {
      debugPrint('UpdateService: $e');
      return UpdateStatus.none;
    }
  }

  @visibleForTesting
  static UpdateStatus statusFor({required String current, required String latest, required String minimum}) {
    if (minimum.trim().isNotEmpty && compare(current, minimum) < 0) return UpdateStatus.required;
    if (latest.trim().isNotEmpty && compare(current, latest) < 0) return UpdateStatus.optional;
    return UpdateStatus.none;
  }

  /// Compares "1.2.10" style versions part by part; build suffixes are ignored.
  @visibleForTesting
  static int compare(String a, String b) {
    List<int> parts(String v) =>
        v.trim().split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d.sign;
    }
    return 0;
  }
}
