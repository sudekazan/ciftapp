import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Asks for a store rating: first after the 3rd memory, then again at app
/// launch every [intervalDays] days. The OS decides whether the prompt is
/// actually shown (iOS at most 3 times a year) and does not say whether the
/// user rated, so the store's own limits stop it for people who already did.
class ReviewService {
  ReviewService._();

  static const memoriesBeforeReview = 3;
  static const intervalDays = 7;
  static const _lastAskedKey = 'ciftapp_review_last_requested';

  /// Set by builds that asked only once.
  static const _legacyAskedKey = 'ciftapp_review_requested';

  static Future<void> maybeRequestAfterMemory(int memoryCount) => _maybeRequest(memoryCount);

  static Future<void> maybeRequestOnLaunch(int memoryCount) => _maybeRequest(memoryCount);

  @visibleForTesting
  static bool isDue({required int memoryCount, required DateTime? lastAsked, required DateTime now}) {
    if (memoryCount < memoriesBeforeReview) return false;
    if (lastAsked == null) return true;
    return now.difference(lastAsked) >= const Duration(days: intervalDays);
  }

  static Future<void> _maybeRequest(int memoryCount) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      var lastAsked = DateTime.tryParse(prefs.getString(_lastAskedKey) ?? '');
      if (lastAsked == null && (prefs.getBool(_legacyAskedKey) ?? false)) {
        // Asked by an older build at an unknown time: count from today.
        lastAsked = now;
        await prefs.setString(_lastAskedKey, now.toIso8601String());
      }
      if (!isDue(memoryCount: memoryCount, lastAsked: lastAsked, now: now)) return;
      final review = InAppReview.instance;
      if (!await review.isAvailable()) return;
      await prefs.setString(_lastAskedKey, now.toIso8601String());
      await review.requestReview();
    } catch (e) {
      debugPrint('ReviewService: $e');
    }
  }
}
