import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_links.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/relationship_mode.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/dreams_provider.dart';
import '../../../core/providers/memories_provider.dart';
import '../../../core/providers/plans_provider.dart';
import '../../../core/providers/together_provider.dart';
import '../../../core/services/account_service.dart';
import '../../auth/screens/pairing_screen.dart';
import '../../../core/premium/premium_gate.dart';
import 'mode_switch_sheet.dart';
import 'privacy_policy_sheet.dart';
import '../widgets/account_backup_card.dart';
import '../widgets/notification_settings_tile.dart';
import '../widgets/profile_avatar.dart';
import '../../memories/widgets/export_memories.dart';
import '../../../core/constants/text_limits.dart';
import '../../../core/widgets/dialog_actions.dart';

class ProfileSettingsScreen extends StatelessWidget {
  const ProfileSettingsScreen({super.key});

  void _showEditNameDialog(BuildContext context, String currentName) {
    final controller = TextEditingController(text: currentName);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.text('profile_edit_name')),
        content: TextField(
          textCapitalization: TextCapitalization.words,
          controller: controller,
          inputFormatters: TextLimits.max(TextLimits.name),
          autofocus: true,
          decoration: InputDecoration(
            labelText: l10n.text('profile_name_label'),
            prefixIcon: Icon(Icons.person_rounded, color: AppColors.primary),
          ),
        ),
        actions: dialogActions([
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.text('cancel')),
          ),
          ElevatedButton(
            style: AppTheme.dialogButtonStyle(),
            onPressed: () {
              final newName = controller.text.trim();
              if (newName.isNotEmpty) {
                appState.updateUserName(newName);
              }
              Navigator.pop(ctx);
            },
            child: Text(l10n.text('save')),
          ),
        ]),
      ),
    );
  }

  void _showChangeStartDatePicker(BuildContext context, DateTime currentDate) async {
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate,
      firstDate: DateTime(1980),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      await appState.updateRelationshipStartDate(picked);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).text('profile_start_date_updated')),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    }
  }

  Future<void> _pickBirthday(BuildContext context, DateTime? current) async {
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (picked != null) await appState.setMyBirthday(picked);
  }

  /// Opens the mail app with the app version in the subject line.
  Future<void> _contactSupport(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    var version = '';
    try {
      final info = await PackageInfo.fromPlatform();
      version = 'v${info.version} (${info.buildNumber})';
    } catch (_) {}
    final uri = Uri(
      scheme: 'mailto',
      path: AppLinks.supportEmail,
      // Uri encodes spaces as '+', which some mail apps show literally.
      query: 'subject=${Uri.encodeComponent(l10n.textf('support_email_subject', {'version': version}).trim())}',
    );
    var ok = false;
    try {
      ok = await launchUrl(uri);
    } catch (_) {}
    if (!ok) {
      messenger.showSnackBar(SnackBar(
        content: Text(l10n.textf('support_email_failed', {'email': AppLinks.supportEmail})),
      ));
    }
  }

  void _showDeleteAccountDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    var isDeleting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.text('delete_account')),
          content: isDeleting
              ? const SizedBox(height: 64, child: Center(child: CircularProgressIndicator()))
              : Text(l10n.text('delete_account_warning')),
          actions: isDeleting
              ? null
              : dialogActions([
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(l10n.text('cancel')),
                  ),
                  ElevatedButton(
                    style: AppTheme.dialogButtonStyle(backgroundColor: Colors.redAccent),
                    onPressed: () async {
                      setDialogState(() => isDeleting = true);
                      final nav = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);
                      final memories = Provider.of<MemoriesProvider>(context, listen: false);
                      final dreams = Provider.of<DreamsProvider>(context, listen: false);
                      final plans = Provider.of<PlansProvider>(context, listen: false);
                      final together = Provider.of<TogetherProvider>(context, listen: false);
                      final result = await appState.deleteAccount(
                        reauthenticate: AccountService.instance.prepareForDeletion,
                      );
                      if (result == DeleteAccountResult.cancelled || result == DeleteAccountResult.failed) {
                        // Nothing was deleted: let the user try again.
                        if (ctx.mounted) Navigator.pop(ctx);
                        messenger.showSnackBar(SnackBar(
                          content: Text(l10n.text(result == DeleteAccountResult.cancelled
                              ? 'delete_account_cancelled'
                              : 'delete_account_failed')),
                        ));
                        return;
                      }
                      await memories.clearAll();
                      await together.clearAll();
                      await dreams.clearAll();
                      await plans.clearAll();
                      if (ctx.mounted) Navigator.pop(ctx);
                      nav.popUntil((route) => route.isFirst);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(l10n.text(result == DeleteAccountResult.deleted
                              ? 'delete_account_done'
                              : 'delete_account_partial')),
                          backgroundColor: Colors.redAccent,
                        ),
                      );
                    },
                    child: Text(l10n.text('delete_permanently')),
                  ),
                ]),
        ),
      ),
    );
  }

  void _showUnpairDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    var isWorking = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.text('unpair_title')),
          content: isWorking
              ? const SizedBox(height: 64, child: Center(child: CircularProgressIndicator()))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.text('unpair_warning')),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => exportMemoriesPdf(ctx),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: Text(l10n.text('export_pdf_before_leaving')),
                    ),
                  ],
                ),
          actions: isWorking
              ? null
              : dialogActions([
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(l10n.text('cancel')),
                  ),
                  ElevatedButton(
                    style: AppTheme.dialogButtonStyle(backgroundColor: Colors.redAccent),
                    onPressed: () async {
                      setDialogState(() => isWorking = true);
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await appState.unpairCouple();
                        if (ctx.mounted) Navigator.pop(ctx);
                        messenger.showSnackBar(SnackBar(content: Text(l10n.text('unpair_done'))));
                      } catch (_) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        messenger.showSnackBar(SnackBar(
                          content: Text(l10n.text('unpair_failed')),
                          backgroundColor: Colors.redAccent,
                        ));
                      }
                    },
                    child: Text(l10n.text('unpair_btn')),
                  ),
                ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppStateProvider>(context);
    final user = appState.currentUser;
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.text('profile_title')),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // Profile Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  // Tap to choose a profile photo (the partner sees it too).
                  ProfileAvatar(
                    name: user.name,
                    photoUrl: appState.myPhotoUrl,
                    size: 60,
                    showEditBadge: true,
                    onTap: () => ProfilePhotoPicker.show(context),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                user.name,
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 18),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => _showEditNameDialog(context, user.name),
                              child: const Icon(Icons.edit_outlined, size: 16, color: AppColors.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.isPaired
                              ? l10n.textf('profile_paired_with', {'name': user.partnerName ?? l10n.text('partner_fallback')})
                              : l10n.text('unpaired_warning'),
                          style: TextStyle(
                            color: user.isPaired ? AppColors.accentTeal : AppColors.primary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        GestureDetector(
                          onTap: () => _showChangeStartDatePicker(context, user.relationshipStartDate),
                          child: Row(
                            children: [
                              Text(
                                '${user.daysTogether} ${l10n.text('profile_days_together_suffix')}',
                                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.edit_calendar_rounded, size: 13, color: AppColors.primary),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Premium Banner
          GestureDetector(
            onTap: () => PremiumGate.openPaywall(context, PaywallSource.profile),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: user.isPremium ? AppColors.purpleGradient : AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.isPremium ? l10n.text('profile_premium_active') : l10n.text('profile_upgrade_premium'),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.isPremium
                              ? (appState.isPremiumFromPartner
                                  ? l10n.textf('subscription_from_partner', {'name': user.partnerName ?? l10n.text('partner_fallback')})
                                  : l10n.text('premium_feat_couple_desc'))
                              : l10n.text('premium_subtitle'),
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Section 1: Partner & Mode & Dates
          _buildSectionHeader(theme, l10n.text('profile_section_relationship')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.calendar_month_rounded, color: AppColors.primary),
                  title: Text(l10n.text('profile_start_date')),
                  subtitle: Text(
                    '${DateFormat('d MMMM yyyy').format(user.relationshipStartDate)} (${user.daysTogether} ${l10n.text('days_together')})',
                  ),
                  trailing: const Icon(Icons.edit_calendar_rounded, size: 20),
                  onTap: () => _showChangeStartDatePicker(context, user.relationshipStartDate),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cake_outlined, color: AppColors.primary),
                  title: Text(l10n.text('profile_birthday')),
                  subtitle: Text(appState.myBirthday == null
                      ? l10n.text('profile_birthday_empty')
                      : DateFormat('d MMMM yyyy', appState.currentLanguage).format(appState.myBirthday!)),
                  trailing: appState.myBirthday == null
                      ? const Icon(Icons.chevron_right_rounded)
                      : IconButton(
                          tooltip: l10n.text('profile_birthday_remove'),
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => appState.setMyBirthday(null),
                        ),
                  onTap: () => _pickBirthday(context, appState.myBirthday),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.favorite_outline_rounded, color: AppColors.primary),
                  title: Text(l10n.text('partner_pairing')),
                  // A paired user's own invite code is no longer valid: show the partner instead.
                  subtitle: Text(user.isPaired
                      ? [
                          l10n.textf('paired_with', {'name': user.partnerName ?? l10n.text('partner_fallback')}),
                          if (appState.pairedSince case final since?)
                            l10n.textf('paired_since', {
                              'date': DateFormat('d MMMM yyyy', appState.currentLanguage).format(since),
                            }),
                        ].join('\n')
                      : l10n.text('unpaired_warning')),
                  trailing: user.isPaired ? null : const Icon(Icons.chevron_right_rounded),
                  onTap: user.isPaired
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const PairingScreen(isModal: true)),
                          );
                        },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    user.mode == RelationshipMode.longDistance ? Icons.flight_takeoff_rounded : Icons.home_rounded,
                    color: AppColors.primary,
                  ),
                  title: Text(l10n.text('change_mode')),
                  subtitle: Text(user.mode.title(l10n)),
                  trailing: const Icon(Icons.swap_horiz_rounded),
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => const ModeSwitchSheet(),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Section 2: Preferences
          _buildSectionHeader(theme, l10n.text('profile_section_preferences')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.language_rounded, color: AppColors.secondary),
                  title: Text(l10n.text('language')),
                  subtitle: Text(appState.currentLanguage == 'tr' ? 'Türkçe 🇹🇷' : 'English 🇬🇧'),
                  trailing: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'tr', label: Text('TR')),
                      ButtonSegment(value: 'en', label: Text('EN')),
                    ],
                    selected: {appState.currentLanguage},
                    onSelectionChanged: (val) {
                      appState.setLanguage(val.first);
                    },
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    appState.isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    color: AppColors.secondary,
                  ),
                  title: Text(l10n.text('profile_dark_mode')),
                  value: appState.isDarkMode,
                  onChanged: (_) => appState.toggleTheme(),
                ),
                const NotificationSettingsTile(),
              ],
            ),
          ),
          const SizedBox(height: 16),

          const AccountBackupCard(),
          const SizedBox(height: 16),

          // Section 3: Privacy & Legal
          _buildSectionHeader(theme, l10n.text('profile_section_legal')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.privacy_tip_outlined, color: AppColors.textSecondaryOf(context)),
                  title: Text(l10n.text('privacy_policy')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const SizedBox(height: 500, child: PrivacyPolicySheet()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.description_outlined, color: AppColors.textSecondaryOf(context)),
                  title: Text(l10n.text('terms_of_use')),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                  onTap: () => AppLinks.open(context, AppLinks.termsOfUse),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.support_agent_rounded, color: AppColors.textSecondaryOf(context)),
                  title: Text(l10n.text('support_feedback')),
                  subtitle: Text(l10n.text('support_feedback_sub'), style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.mail_outline_rounded, size: 20),
                  onTap: () => _contactSupport(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.picture_as_pdf_outlined, color: AppColors.textSecondaryOf(context)),
                  title: Text(l10n.text('export_pdf_tile')),
                  subtitle: Text(l10n.text('export_pdf_tile_sub'), style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => exportMemoriesPdf(context),
                ),
                if (user.isPaired) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.heart_broken_outlined, color: Colors.redAccent),
                    title: Text(l10n.text('unpair_title'), style: const TextStyle(color: Colors.redAccent)),
                    onTap: () => _showUnpairDialog(context),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                  title: Text(l10n.text('delete_account'), style: const TextStyle(color: Colors.redAccent)),
                  onTap: () => _showDeleteAccountDialog(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          Center(
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) => Text(
                [
                  if (snapshot.data case final info?) 'Yanyana v${info.version}',
                  l10n.text('made_with_love'),
                ].join(' • '),
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(ThemeData theme, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.primary),
      ),
    );
  }
}
