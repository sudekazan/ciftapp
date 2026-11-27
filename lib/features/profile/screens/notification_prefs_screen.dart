import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/notification_prefs.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/services/notification_service.dart';

/// Bildirim türlerini tek tek açıp kapatma ve gece sessiz saatleri.
/// Tercihler çift belgesine yazılır; sunucu push göndermeden önce bakar.
class NotificationPrefsScreen extends StatefulWidget {
  const NotificationPrefsScreen({super.key});

  @override
  State<NotificationPrefsScreen> createState() => _NotificationPrefsScreenState();
}

class _NotificationPrefsScreenState extends State<NotificationPrefsScreen> {
  AuthorizationStatus? _status;

  @override
  void initState() {
    super.initState();
    NotificationService.instance.permissionStatus().then((s) {
      if (mounted) setState(() => _status = s);
    }).catchError((_) {});
  }

  static const _icons = {
    NotificationCategory.pulse: Icons.favorite_rounded,
    NotificationCategory.dailyQuestion: Icons.question_answer_rounded,
    NotificationCategory.memories: Icons.photo_library_rounded,
    NotificationCategory.notes: Icons.mail_rounded,
    NotificationCategory.plans: Icons.event_note_rounded,
    NotificationCategory.reminders: Icons.alarm_rounded,
    NotificationCategory.celebrations: Icons.celebration_rounded,
    NotificationCategory.completed: Icons.task_alt_rounded,
  };

  String _hour(int h) => '${h.toString().padLeft(2, '0')}:00';

  Widget _hourPicker(BuildContext context, String label, int value, bool enabled, ValueChanged<int> onChanged) {
    return ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsets.only(left: 72, right: 16),
      title: Text(label),
      trailing: DropdownButton<int>(
        value: value,
        underline: const SizedBox.shrink(),
        onChanged: enabled ? (v) => v == null ? null : onChanged(v) : null,
        items: [
          for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text(_hour(h))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final appState = Provider.of<AppStateProvider>(context);
    final prefs = appState.notificationPrefs;
    final theme = Theme.of(context);
    final systemOff = _status == AuthorizationStatus.denied;

    Widget header(String text) => Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(
            text,
            style: theme.textTheme.titleMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.primary),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('notif_prefs_title'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          if (systemOff) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.notifications_off_rounded, color: AppColors.secondary),
                title: Text(l10n.text('notif_prefs_system_off'), style: const TextStyle(fontSize: 13)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: NotificationService.instance.openSystemSettings,
              ),
            ),
            const SizedBox(height: 16),
          ],
          header(l10n.text('notif_prefs_types_header')),
          Card(
            child: Column(
              children: [
                for (final (i, c) in NotificationCategory.values.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  SwitchListTile(
                    secondary: Icon(_icons[c], color: AppColors.secondary),
                    title: Text(l10n.text('notif_cat_${c.name}')),
                    subtitle: Text(l10n.text('notif_cat_${c.name}_sub'), style: const TextStyle(fontSize: 12)),
                    value: prefs.isOn(c),
                    onChanged: (on) => appState.setNotificationPrefs(prefs.toggled(c, on)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          header(l10n.text('notif_quiet_header')),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.bedtime_rounded, color: AppColors.secondary),
                  title: Text(l10n.text('notif_quiet_title')),
                  subtitle: Text(l10n.text('notif_quiet_sub'), style: const TextStyle(fontSize: 12)),
                  value: prefs.quiet,
                  onChanged: (on) => appState.setNotificationPrefs(prefs.copyWith(quiet: on)),
                ),
                const Divider(height: 1),
                _hourPicker(context, l10n.text('notif_quiet_from'), prefs.quietStart, prefs.quiet,
                    (h) => appState.setNotificationPrefs(prefs.copyWith(quietStart: h))),
                _hourPicker(context, l10n.text('notif_quiet_to'), prefs.quietEnd, prefs.quiet,
                    (h) => appState.setNotificationPrefs(prefs.copyWith(quietEnd: h))),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
