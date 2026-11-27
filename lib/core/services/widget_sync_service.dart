import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:home_widget/home_widget.dart';
import '../localization/app_localizations.dart';

/// Pushes a small snapshot of the relationship (start date, partner name,
/// pairing status) to a shared App Group container so the iOS home screen /
/// lock screen widget can render "N days together" without ever talking to
/// Firestore itself. The widget extension reads these same keys with
/// `UserDefaults(suiteName: appGroupId)`.
///
/// The Android widget (`YanyanaDaysWidgetProvider`) reads the same keys
/// from home_widget's SharedPreferences.
///
/// Safe to call before the widget extension exists (e.g. an iOS build that
/// hasn't added it to Xcode yet): failures are swallowed.
class WidgetSyncService {
  WidgetSyncService._();

  /// Must match the App Group added to both the Runner target and the
  /// widget extension target in Xcode (Signing & Capabilities > App Groups).
  static const String appGroupId = 'group.com.sudekazan.yanyana';

  /// Must match the `kind` string the SwiftUI widget declares.
  static const String iOSWidgetKind = 'YanyanaDaysWidget';

  /// The Android `AppWidgetProvider` (android/app/src/main/kotlin/...).
  static const String androidWidgetProvider = 'com.sudekazan.yanyana.YanyanaDaysWidgetProvider';

  static bool _appGroupSet = false;

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<void> sync({
    required DateTime? startDate,
    required String? partnerName,
    required bool isPaired,
    DateTime? reunionDate,
    String? reunionLocation,
    String language = 'tr',
  }) async {
    try {
      if (!_appGroupSet) {
        await HomeWidget.setAppGroupId(appGroupId);
        _appGroupSet = true;
      }
      await HomeWidget.saveWidgetData<String>('relationship_start_date', startDate?.toIso8601String());
      // Plain day / epoch values: Swift cannot parse a local ISO date without
      // a time zone ("2024-01-01T00:00:00.000").
      await HomeWidget.saveWidgetData<String>('relationship_start_day', startDate == null ? null : _day(startDate));
      final upcoming = reunionDate != null && reunionDate.isAfter(DateTime.now());
      await HomeWidget.saveWidgetData<int>('reunion_at_ms', upcoming ? reunionDate.millisecondsSinceEpoch : null);
      await HomeWidget.saveWidgetData<String>('reunion_location', upcoming ? reunionLocation : null);
      await HomeWidget.saveWidgetData<String>('language', language);
      await HomeWidget.saveWidgetData<String>('partner_name', partnerName);
      await HomeWidget.saveWidgetData<bool>('is_paired', isPaired);
      // The Android widget shows the app's own translations (app language,
      // not the phone language).
      final l10n = AppLocalizations(Locale(language));
      await HomeWidget.saveWidgetData<String>('widget_days_together', l10n.text('widget_days_together'));
      await HomeWidget.saveWidgetData<String>('widget_reunion_days', l10n.text('widget_reunion_days'));
      await HomeWidget.saveWidgetData<String>('widget_reunion_today', l10n.text('widget_reunion_today'));
      await HomeWidget.updateWidget(
        iOSName: iOSWidgetKind,
        qualifiedAndroidName: defaultTargetPlatform == TargetPlatform.android ? androidWidgetProvider : null,
      );
    } catch (e) {
      debugPrint('WidgetSyncService: sync failed (widget extension may not be set up yet): $e');
    }
  }
}
