import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

/// Pushes a small snapshot of the relationship (start date, partner name,
/// pairing status) to a shared App Group container so the iOS home screen /
/// lock screen widget can render "N days together" without ever talking to
/// Firestore itself. The widget extension reads these same keys with
/// `UserDefaults(suiteName: appGroupId)`.
///
/// Safe to call before the widget extension exists (e.g. on Android, or on
/// an iOS build that hasn't added it to Xcode yet): failures are swallowed.
class WidgetSyncService {
  WidgetSyncService._();

  /// Must match the App Group added to both the Runner target and the
  /// widget extension target in Xcode (Signing & Capabilities > App Groups).
  static const String appGroupId = 'group.com.sudekazan.yanyana';

  /// Must match the `kind` string the SwiftUI widget declares.
  static const String iOSWidgetKind = 'YanyanaDaysWidget';

  static bool _appGroupSet = false;

  static Future<void> sync({
    required DateTime? startDate,
    required String? partnerName,
    required bool isPaired,
  }) async {
    try {
      if (!_appGroupSet) {
        await HomeWidget.setAppGroupId(appGroupId);
        _appGroupSet = true;
      }
      await HomeWidget.saveWidgetData<String>('relationship_start_date', startDate?.toIso8601String());
      await HomeWidget.saveWidgetData<String>('partner_name', partnerName);
      await HomeWidget.saveWidgetData<bool>('is_paired', isPaired);
      await HomeWidget.updateWidget(iOSName: iOSWidgetKind);
    } catch (e) {
      debugPrint('WidgetSyncService: sync failed (widget extension may not be set up yet): $e');
    }
  }
}
