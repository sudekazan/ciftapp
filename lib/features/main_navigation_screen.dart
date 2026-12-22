import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/constants/app_links.dart';
import '../core/localization/app_localizations.dart';
import '../core/premium/premium_gate.dart';
import '../core/providers/app_state_provider.dart';
import '../core/providers/memories_provider.dart';
import '../core/services/account_service.dart';
import '../core/services/deep_link_service.dart';
import '../core/services/review_service.dart';
import '../core/services/update_service.dart';
import 'auth/screens/pairing_screen.dart';
import '../core/services/connection_status.dart';
import '../core/services/notification_service.dart';
import '../core/widgets/offline_banner.dart';
import '../core/widgets/top_notification_banner.dart';
import '../core/services/purchase_service.dart';
import 'dreams/screens/dreams_screen.dart';
import 'home/screens/home_screen.dart';
import 'memories/screens/memories_screen.dart';
import 'memories/screens/add_memory_screen.dart';
import 'memories/screens/memory_detail_screen.dart';
import 'plans/screens/plans_screen.dart';
import 'profile/widgets/account_backup_card.dart';
import 'together/screens/daily_question_detail_screen.dart';
import '../core/widgets/dialog_actions.dart';

class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;
  const MainNavigationScreen({super.key, this.initialIndex = 0});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();

  /// Tab that a push of [type] belongs to.
  static int? tabForNotification(String? type) => switch (type) {
        'thinking_of_you' || 'reunion' || 'reminder' || 'celebration' || 'mode' => 0,
        // Daily question and games are on the home screen.
        'daily_question' || 'nudge' || 'reaction_answer' => 0,
        'note' || 'bucket' || 'reaction_note' => 1,
        'events' || 'tasks' || 'shopping' || 'event_reminder' || 'task_done' || 'shopping_done' || 'watchlist' => 2,
        'memory' || 'countdowns' || 'reaction_memory' || 'reunion_memory' || 'on_this_day' => 3,
        _ => null,
      };

  /// Sub tab of Plans that a push of [type] belongs to.
  static int? plansTabForNotification(String? type) => switch (type) {
        'events' || 'event_reminder' => PlansScreen.calendarTab,
        'tasks' || 'task_done' => PlansScreen.tasksTab,
        'shopping' || 'shopping_done' => PlansScreen.shoppingTab,
        'watchlist' => PlansScreen.watchlistTab,
        _ => null,
      };
}

class _MainNavigationScreenState extends State<MainNavigationScreen> with WidgetsBindingObserver {
  late int _currentIndex;
  bool _firstFrameDone = false;
  bool _pairingPromptsStarted = false;
  bool _soloPromptChecked = false;

  /// Other prompts wait until the update check of this launch is over.
  bool _updateCheckDone = false;
  bool _updatePromptShown = false;

  static const _celebratedAtKey = 'ciftapp_paired_celebrated_at';
  static const _soloBackupMemories = 3;

  static const _notifPromptKey = 'ciftapp_notif_prompted';
  static const _backupPromptKey = 'ciftapp_backup_prompted';
  static const _pairedPaywallKey = 'ciftapp_paired_paywall_shown';

  /// Set by builds that showed a paywall right after setup.
  static const _legacyOnboardingPaywallKey = 'ciftapp_onboarding_paywall_shown';

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    WidgetsBinding.instance.addObserver(this);
    // Pushes that arrive while the app is open are shown inside the app on
    // both platforms (see NotificationService.init).
    NotificationService.instance.onMessageReceived = _showForegroundMessage;
    NotificationService.instance.onNotificationTap = _openFromNotification;
    DeepLinkService.instance.pendingInviteCode.addListener(_handleInviteLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _firstFrameDone = true;
      _runLaunchPrompts();
      _handleInviteLink();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    DeepLinkService.instance.pendingInviteCode.removeListener(_handleInviteLink);
    if (NotificationService.instance.onMessageReceived == _showForegroundMessage) {
      NotificationService.instance.onMessageReceived = null;
    }
    NotificationService.instance.onNotificationTap = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Photos that could not be uploaded earlier are retried when the app returns.
    if (state == AppLifecycleState.resumed && mounted) {
      Provider.of<MemoriesProvider>(context, listen: false).retryPendingUploads();
    }
  }

  /// Opens the tab of the push and, when there is one, the item itself: the
  /// memory, or today's question. Other types stop at their tab.
  void _openFromNotification(Map<String, dynamic> data) {
    final type = data['type'] as String?;
    final tab = MainNavigationScreen.tabForNotification(type);
    if (tab == null || !mounted) return;
    final nav = Navigator.of(context);
    nav.popUntil((route) => route.isFirst);
    setState(() => _currentIndex = tab);
    final plansTab = MainNavigationScreen.plansTabForNotification(type);
    if (plansTab != null) PlansScreen.openTab.value = plansTab;
    if (type == 'reunion_memory') {
      // "How did your reunion go?": straight to a new memory of that day.
      final location = data['location'] as String?;
      openAddMemory(
        context,
        date: DateTime.tryParse(data['date'] as String? ?? ''),
        location: (location == null || location.isEmpty) ? null : location,
      );
      return;
    }
    final detail = _detailScreenFor(type, data);
    if (detail != null) nav.push(MaterialPageRoute(builder: (_) => detail));
  }

  Widget? _detailScreenFor(String? type, Map<String, dynamic> data) {
    switch (type) {
      case 'memory' || 'reaction_memory' || 'on_this_day':
        final id = (data['memoryId'] ?? data['targetId']) as String?;
        // Not synced yet (or deleted): the Memories tab is enough.
        final memory = id == null
            ? null
            : Provider.of<MemoriesProvider>(context, listen: false).memories.where((m) => m.id == id).firstOrNull;
        return memory == null ? null : MemoryDetailScreen(memory: memory);
      case 'daily_question' || 'reaction_answer':
        return const DailyQuestionDetailScreen();
      case 'nudge':
        // The quiz / who-more games have their own tab cards.
        return data['kind'] == 'daily' ? const DailyQuestionDetailScreen() : null;
      default:
        return null;
    }
  }

  /// An invite link was opened (`yanyana://davet?kod=...`).
  void _handleInviteLink() {
    if (!mounted || DeepLinkService.instance.pendingInviteCode.value == null) return;
    final code = DeepLinkService.instance.takeInviteCode();
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    if (code == null) return;
    if (appState.currentUser.isPaired) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).text('invite_link_already_paired'))),
      );
      return;
    }
    if (code == appState.currentUser.inviteCode) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PairingScreen(isModal: true, initialCode: code)),
    );
  }

  void _showForegroundMessage(RemoteMessage message) {
    final n = message.notification;
    if (!mounted || n == null) return;
    // The "thinking of you" pulse already opens its own dialog on the home screen.
    if (message.data['type'] == 'thinking_of_you') return;
    if ((n.title ?? '').isEmpty && (n.body ?? '').isEmpty) return;
    final tab = MainNavigationScreen.tabForNotification(message.data['type'] as String?);
    TopNotificationBanner.show(
      context,
      title: n.title,
      body: n.body,
      onTap: tab == null ? null : () => _openFromNotification(message.data),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also fires when the partner joins while this screen is open.
    final coupleId = context.watch<AppStateProvider>().coupleId;
    ConnectionStatus.instance.watch(coupleId);
    context.watch<MemoriesProvider>();
    if (_firstFrameDone) WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStartPairingPrompts());
  }

  /// Each launch: update check first, then the pairing prompts, then (now
  /// and then) the store rating, so no two of them overlap.
  Future<void> _runLaunchPrompts() async {
    await _maybeShowUpdatePrompt();
    _updateCheckDone = true;
    if (!mounted) return;
    await _maybeStartPairingPrompts();
    if (!mounted || _updatePromptShown) return;
    final memories = Provider.of<MemoriesProvider>(context, listen: false).memories.length;
    await ReviewService.maybeRequestOnLaunch(memories);
  }

  Future<void> _maybeShowUpdatePrompt() async {
    final status = await UpdateService.check();
    if (status == UpdateStatus.none || !mounted) return;
    _updatePromptShown = true;
    final required = status == UpdateStatus.required;
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      barrierDismissible: !required,
      builder: (ctx) => PopScope(
        canPop: !required,
        child: AlertDialog(
          icon: const Icon(Icons.system_update_rounded, color: AppColors.primary, size: 36),
          title: Text(l10n.text('update_title'), textAlign: TextAlign.center),
          content: Text(
            l10n.text(required ? 'update_required_body' : 'update_body'),
            textAlign: TextAlign.center,
          ),
          actions: dialogActions([
            if (!required)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.text('update_later')),
              ),
            ElevatedButton(
              // Alone (required update) it stays full width.
              style: required ? null : AppTheme.dialogButtonStyle(),
              onPressed: () {
                // A required update keeps the dialog open behind the store.
                if (!required) Navigator.pop(ctx);
                AppLinks.open(context, UpdateService.storeUrl);
              },
              child: Text(l10n.text('update_now')),
            ),
          ]),
        ),
      ),
    );
  }

  /// Nothing is prompted before pairing: the paywall sells "one membership,
  /// two people" and notifications are about the partner. Once paired, a
  /// dismissible paywall is shown once, then the notification prompt, then
  /// (if the account is still anonymous) the account-backup prompt,
  /// sequenced so none of them ever overlap.
  Future<void> _maybeStartPairingPrompts() async {
    if (!mounted || !_updateCheckDone || _pairingPromptsStarted) return;
    if (!Provider.of<AppStateProvider>(context, listen: false).currentUser.isPaired) {
      await _maybeSuggestSoloBackup();
      return;
    }
    _pairingPromptsStarted = true;
    // The pairing moment is celebrated first; the paywall waits for a later
    // visit so it never interrupts it.
    final celebratedNow = await _maybeCelebratePairing();
    if (!mounted) return;
    if (!celebratedNow) await _maybeShowPairedPaywall();
    if (!mounted) return;
    await _maybeAskForNotifications();
    if (!mounted) return;
    await _maybeShowAccountBackupPrompt();
  }

  /// Once, when the couple pairs. Returns whether it was shown now.
  Future<bool> _maybeCelebratePairing() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_celebratedAtKey) != null) return false;
    await prefs.setString(_celebratedAtKey, DateTime.now().toIso8601String());
    // Users of earlier builds already saw the paywall after pairing.
    if ((prefs.getBool(_pairedPaywallKey) ?? false) || !mounted) return false;
    final l10n = AppLocalizations.of(context);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final partner = appState.currentUser.partnerName ?? l10n.text('partner_fallback');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.favorite_rounded, color: AppColors.primary, size: 40),
        title: Text(l10n.text('paired_celebrate_title'), textAlign: TextAlign.center),
        content: Text(l10n.textf('paired_celebrate_body', {'name': partner}), textAlign: TextAlign.center),
        actions: [
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.text('paired_celebrate_btn'))),
        ],
      ),
    );
    return true;
  }

  /// A solo user also loses everything on a new phone: suggest backing up
  /// once they have a few memories.
  Future<void> _maybeSuggestSoloBackup() async {
    if (_soloPromptChecked || !mounted) return;
    final count = Provider.of<MemoriesProvider>(context, listen: false).memories.length;
    if (count < _soloBackupMemories) return;
    _soloPromptChecked = true;
    await _maybeShowAccountBackupPrompt();
  }

  Future<void> _maybeShowPairedPaywall() async {
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getBool(_pairedPaywallKey) ?? false) || !PurchaseService.instance.isConfigured) return;
    // Not in the same visit as the celebration: at least a few hours later.
    final celebrated = DateTime.tryParse(prefs.getString(_celebratedAtKey) ?? '');
    if (celebrated != null && DateTime.now().difference(celebrated) < const Duration(hours: 6)) return;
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
    // Apple 5.1.1(iv): the screen before the system prompt has a single
    // "Continue" and always leads to the system prompt, where the user decides.
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.notifications_active_rounded, color: AppColors.primary, size: 36),
        title: Text(l10n.text('notif_prompt_title'), textAlign: TextAlign.center),
        content: Text(l10n.text('notif_prompt_body'), textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.text('notif_prompt_continue')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    await NotificationService.instance.requestPermission();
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
      const MemoriesScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const OfflineBanner(),
          Container(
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
              children: [
                _buildNavItem(0, Icons.home_rounded, Icons.home_outlined, l10n.text('nav_home')),
                _buildNavItem(1, Icons.auto_awesome_rounded, Icons.auto_awesome_outlined, l10n.text('nav_dreams')),
                _buildNavItem(2, Icons.calendar_today_rounded, Icons.calendar_today_outlined, l10n.text('nav_plans')),
                _buildNavItem(3, Icons.photo_library_rounded, Icons.photo_library_outlined, l10n.text('nav_memories')),
              ],
            ),
          ),
        ),
      ),
        ],
      ),
    );
  }

  static const _tabCount = 4;

  Widget _buildNavItem(int index, IconData activeIcon, IconData inactiveIcon, String label) {
    final isSelected = _currentIndex == index;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = isSelected ? AppColors.primary : (isDark ? AppColors.darkTextSecondary : AppColors.textSecondary);

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: AppLocalizations.of(context).textf('a11y_tab', {'label': label, 'i': index + 1, 'n': _tabCount}),
        excludeSemantics: true,
        child: InkWell(
          key: Key('nav_$index'),
          onTap: () => _onTabTapped(index),
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? (isDark ? AppColors.primaryDark.withValues(alpha: 0.3) : AppColors.primarySoft)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isSelected ? activeIcon : inactiveIcon, color: color, size: 22),
                const SizedBox(height: 4),
                // Long labels shrink instead of overflowing at large text sizes.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
