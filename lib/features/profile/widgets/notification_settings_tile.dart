import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/notification_service.dart';
import '../screens/notification_prefs_screen.dart';

/// Shows whether push notifications are on and lets the user turn them on
/// later (the pairing prompt is shown only once).
class NotificationSettingsTile extends StatefulWidget {
  const NotificationSettingsTile({super.key});

  @override
  State<NotificationSettingsTile> createState() => _NotificationSettingsTileState();
}

class _NotificationSettingsTileState extends State<NotificationSettingsTile> with WidgetsBindingObserver {
  AuthorizationStatus? _status;

  bool get _isOn =>
      _status == AuthorizationStatus.authorized || _status == AuthorizationStatus.provisional;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may have changed it in the system Settings app.
    if (state == AppLifecycleState.resumed) _load(refreshToken: true);
  }

  Future<void> _load({bool refreshToken = false}) async {
    final status = await NotificationService.instance.permissionStatus();
    if (refreshToken && (status == AuthorizationStatus.authorized || status == AuthorizationStatus.provisional)) {
      await NotificationService.instance.refreshToken();
    }
    if (mounted) setState(() => _status = status);
  }

  Future<void> _onTap() async {
    if (_status == AuthorizationStatus.notDetermined) {
      await NotificationService.instance.requestPermission();
      await _load();
    } else {
      await NotificationService.instance.openSystemSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_status == null) return const SizedBox.shrink();
    // The divider lives here so nothing is left behind when Firebase is off.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 1),
        ListTile(
          leading: Icon(
            _isOn ? Icons.notifications_active_rounded : Icons.notifications_off_rounded,
            color: AppColors.secondary,
          ),
          title: Text(l10n.text('notif_settings_title')),
          subtitle: Text(l10n.text(_isOn ? 'notif_status_on' : 'notif_status_off')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _onTap,
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.tune_rounded, color: AppColors.secondary),
          title: Text(l10n.text('notif_prefs_title')),
          subtitle: Text(l10n.text('notif_prefs_tile_sub')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotificationPrefsScreen()),
          ),
        ),
      ],
    );
  }
}
