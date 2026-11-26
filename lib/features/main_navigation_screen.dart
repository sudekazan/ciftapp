import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/app_colors.dart';
import '../core/localization/app_localizations.dart';
import '../core/premium/premium_gate.dart';
import '../core/providers/app_state_provider.dart';
import '../core/services/account_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/purchase_service.dart';
import 'dreams/screens/dreams_screen.dart';
import 'home/screens/home_screen.dart';
import 'memories/screens/memories_screen.dart';
import 'plans/screens/plans_screen.dart';
import 'profile/widgets/account_backup_card.dart';
import 'together/screens/together_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;
  const MainNavigationScreen({super.key, this.initialIndex = 0});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  late int _currentIndex;
  bool _firstFrameDone = false;
  bool _pairingPromptsStarted = false;

  static const _notifPromptKey = 'ciftapp_notif_prompted';
  static const _backupPromptKey = 'ciftapp_backup_prompted';
  static const _pairedPaywallKey = 'ciftapp_paired_paywall_shown';

  /// Set by builds that showed a paywall right after setup.
  static const _legacyOnboardingPaywallKey = 'ciftapp_onboarding_paywall_shown';

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    // Android does not show a push while the app is open (iOS does, see
    // NotificationService.init), so show it inside the app instead.
    if (defaultTargetPlatform == TargetPlatform.android) {
      NotificationService.instance.onMessageReceived = _showForegroundMessage;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _firstFrameDone = true;
      _maybeStartPairingPrompts();
    });
  }

  @override
  void dispose() {
    if (NotificationService.instance.onMessageReceived == _showForegroundMessage) {
      NotificationService.instance.onMessageReceived = null;
    }
    super.dispose();
  }

  void _showForegroundMessage(RemoteMessage message) {
    final n = message.notification;
    if (!mounted || n == null) return;
    final text = [n.title, n.body].whereType<String>().where((t) => t.isNotEmpty).join('\n');
    if (text.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also fires when the partner joins while this screen is open.
    context.watch<AppStateProvider>();
    if (_firstFrameDone) WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStartPairingPrompts());
  }

  /// Nothing is prompted before pairing: the paywall sells "one membership,
  /// two people" and notifications are about the partner. Once paired, a
  /// dismissible paywall is shown once, then the notification prompt, then
  /// (if the account is still anonymous) the account-backup prompt,
  /// sequenced so none of them ever overlap.
  Future<void> _maybeStartPairingPrompts() async {
    if (!mounted || _pairingPromptsStarted) return;
    if (!Provider.of<AppStateProvider>(context, listen: false).currentUser.isPaired) return;
    _pairingPromptsStarted = true;
    await _maybeShowPairedPaywall();
    if (!mounted) return;
    await _maybeAskForNotifications();
    if (!mounted) return;
    await _maybeShowAccountBackupPrompt();
  }

  Future<void> _maybeShowPairedPaywall() async {
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getBool(_pairedPaywallKey) ?? false) || !PurchaseService.instance.isConfigured) return;
    // Users of earlier builds already had their one prompt after setup.
    if (prefs.getBool(_legacyOnboardingPaywallKey) ?? false) {
      await prefs.setBool(_pairedPaywallKey, true);
      return;
    }
    // The partner's membership syncs right after pairing; let it arrive so a
    // couple that already has Premium is not asked to buy it again.
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    await prefs.setBool(_pairedPaywallKey, true);
    if (!mounted || PremiumGate.isPremium(context)) return;
    await PremiumGate.openPaywall(context, PaywallSource.paired);
  }

  Future<void> _maybeAskForNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_notifPromptKey) ?? false) return;
    if (await NotificationService.instance.hasAskedPermission()) return;
    await prefs.setBool(_notifPromptKey, true);
    if (!mounted) return;

    final l10n = AppLocalizations.of(context);
    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.notifications_active_rounded, color: AppColors.primary, size: 36),
        title: Text(l10n.text('notif_prompt_title'), textAlign: TextAlign.center),
        content: Text(l10n.text('notif_prompt_body'), textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.text('notif_prompt_later')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.text('notif_prompt_allow')),
          ),
        ],
      ),
    );
    if (allow == true) await NotificationService.instance.requestPermission();
  }

  /// Once, right after pairing: the account is still anonymous, so a new
  /// phone or reinstall would lose it. Shown only when a provider (Apple /
  /// Google) is actually available and not already linked.
  Future<void> _maybeShowAccountBackupPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_backupPromptKey) ?? false) return;
    await prefs.setBool(_backupPromptKey, true);

    final accounts = AccountService.instance;
    if (accounts.availableProviders.isEmpty || accounts.linkedProviders.isNotEmpty) return;
    if (!mounted) return;

    final l10n = AppLocalizations.of(context);
    bool busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          icon: const Icon(Icons.cloud_off_rounded, color: AppColors.accentGold, size: 36),
          title: Text(l10n.text('account_backup_title'), textAlign: TextAlign.center),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.text('account_backup_desc'), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              AccountProviderButtons(
                providers: accounts.availableProviders,
                busy: busy,
                onPressed: (provider) async {
                  setDialogState(() => busy = true);
                  final result = await accounts.link(provider);
                  if (!ctx.mounted) return;
                  setDialogState(() => busy = false);
                  if (result == LinkResult.cancelled) return;
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.text('account_link_${result.name}'))),
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: Text(l10n.text('notif_prompt_later')),
            ),
          ],
        ),
      ),
    );
  }

  void _onTabTapped(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final pages = [
      HomeScreen(onTabChangeRequested: _onTabTapped),
      const DreamsScreen(),
      const PlansScreen(),
      const TogetherScreen(),
      const MemoriesScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCardBg : Colors.white,
          border: Border(
            top: BorderSide(
              color: isDark ? AppColors.darkDivider : AppColors.divider,
              width: 1,
            ),
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, -3),
              ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(0, Icons.home_rounded, Icons.home_outlined, l10n.text('nav_home')),
                _buildNavItem(1, Icons.auto_awesome_rounded, Icons.auto_awesome_outlined, l10n.text('nav_dreams')),
                _buildNavItem(2, Icons.calendar_today_rounded, Icons.calendar_today_outlined, l10n.text('nav_plans')),
                _buildNavItem(3, Icons.favorite_rounded, Icons.favorite_border_rounded, l10n.text('nav_together')),
                _buildNavItem(4, Icons.photo_library_rounded, Icons.photo_library_outlined, l10n.text('nav_memories')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData activeIcon, IconData inactiveIcon, String label) {
    final isSelected = _currentIndex == index;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return InkWell(
      onTap: () => _onTabTapped(index),
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? AppColors.primaryDark.withValues(alpha: 0.3) : AppColors.primarySoft)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? activeIcon : inactiveIcon,
              color: isSelected ? AppColors.primary : (isDark ? AppColors.darkTextSecondary : AppColors.textSecondary),
              size: 22,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.primary : (isDark ? AppColors.darkTextSecondary : AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
