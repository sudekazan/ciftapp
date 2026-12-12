import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/pulse_kind.dart';
import '../../../core/premium/limits.dart';
import '../../../core/premium/premium_gate.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../auth/widgets/invite_partner_sheet.dart';

class ThinkingOfYouButton extends StatefulWidget {
  const ThinkingOfYouButton({super.key});

  @override
  State<ThinkingOfYouButton> createState() => _ThinkingOfYouButtonState();
}

class _ThinkingOfYouButtonState extends State<ThinkingOfYouButton> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  bool _recentlyTapped = false;
  DateTime? _lastSeenPulse;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.25), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.25, end: 0.95), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.95, end: 1.15), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0), weight: 20),
    ]).animate(CurvedAnimation(parent: _animController, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  /// Partnerin saatiyle gece mi (sunucudaki varsayılan sessiz saat: 23:00–08:00).
  static bool _isNightFor(int utcOffsetMinutes) {
    final hour = DateTime.now().toUtc().add(Duration(minutes: utcOffsetMinutes)).hour;
    return hour >= 23 || hour < 8;
  }

  Future<void> _onTapHeart() => _send(PulseKind.heart);

  Future<void> _send(PulseKind kind) async {
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    // Nobody would receive it: invite instead of spending a free pulse.
    if (!appState.currentUser.isPaired) {
      await InvitePartnerSheet.show(
        context,
        source: 'pulse',
        message: AppLocalizations.of(context).text('solo_pulse_sheet'),
      );
      return;
    }
    if (!appState.canSendPulse) {
      await PremiumGate.openPaywall(context, PaywallSource.pulseLimit);
      return;
    }
    _animController.forward(from: 0.0);
    await appState.triggerThinkingOfYou(kind: kind);
    if (!mounted) return;

    setState(() => _recentlyTapped = true);
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _recentlyTapped = false);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.favorite_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                kind == PulseKind.heart
                    ? AppLocalizations.of(context).text('pulse_sent')
                    : AppLocalizations.of(context).textf('pulse_kind_sent', {
                        'signal': '${AppLocalizations.of(context).text(kind.labelKey)} ${kind.emoji}',
                      }),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  /// Son sinyalin durumu; hazır sinyalde türünü yazar ("sana iyi geceler dedi 🌙").
  static String _statusText(AppLocalizations l10n, AppStateProvider appState, String partnerName) {
    final kind = appState.lastPulseKind;
    if (!appState.lastPulseFromPartner) {
      return kind == PulseKind.heart
          ? l10n.text('pulse_status_sent')
          : l10n.textf('pulse_kind_sent', {'signal': '${l10n.text(kind.labelKey)} ${kind.emoji}'});
    }
    return kind == PulseKind.heart
        ? l10n.textf('pulse_status_received', {'name': partnerName})
        : '${l10n.textf('pulse_kind_received_${kind.id}', {'name': partnerName})} ${kind.emoji}';
  }

  /// Günaydın ve iyi geceler aynı sinyalle cevaplanır; diğerlerine kalp gider.
  static PulseKind _replyKindFor(PulseKind kind) =>
      kind == PulseKind.morning || kind == PulseKind.night ? kind : PulseKind.heart;

  void _showReceivedThinkingOfYouDialog(BuildContext context, String partnerName, PulseKind kind) {
    final l10n = AppLocalizations.of(context);
    final isHeart = kind == PulseKind.heart;
    final replyKind = _replyKindFor(kind);
    final sameKindReply = replyKind != PulseKind.heart;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: const BoxDecoration(gradient: AppColors.heartGradient, shape: BoxShape.circle),
              child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 44),
            ),
            const SizedBox(height: 16),
            Text(
              isHeart
                  ? l10n.textf('pulse_received_title', {'name': partnerName})
                  : '${l10n.textf('pulse_kind_received_${kind.id}', {'name': partnerName})} ${kind.emoji}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.textf(
                isHeart
                    ? 'pulse_received_body'
                    : sameKindReply
                    ? 'pulse_kind_received_body_${kind.id}'
                    : 'pulse_kind_received_body',
                {'name': partnerName},
              ),
              style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textSecondaryOf(context)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              key: const Key('pulse_reply'),
              onPressed: () {
                Navigator.pop(ctx);
                _send(replyKind);
              },
              icon: sameKindReply
                  ? Text(replyKind.emoji, style: const TextStyle(fontSize: 16, height: 1))
                  : const Icon(Icons.favorite_rounded, size: 18),
              // Dar pencerede tek satırda kalsın: sığmazsa küçülür, alt satıra inmez.
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  l10n.text(sameKindReply ? 'pulse_reply_${replyKind.id}' : 'pulse_reply'),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppStateProvider>(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final user = appState.currentUser;
    final isPaired = user.isPaired;

    // Check if a new live partner heartbeat pulse was received
    if (appState.lastPulseFromPartner &&
        user.lastThinkingOfYou != null &&
        (_lastSeenPulse == null || user.lastThinkingOfYou!.isAfter(_lastSeenPulse!))) {
      _lastSeenPulse = user.lastThinkingOfYou;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showReceivedThinkingOfYouDialog(
            context,
            user.lastThinkingSender ?? AppLocalizations.of(context).text('partner_fallback'),
            appState.lastPulseKind,
          );
        }
      });
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCardBg : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? AppColors.darkDivider : AppColors.divider),
        boxShadow: [
          if (!isDark)
            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('thinking_of_you'),
                      style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.text(isPaired ? 'thinking_of_you_sub' : 'solo_pulse_hint'),
                      style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
                    ),
                    // Late at night for the partner: the pulse may be seen in the morning.
                    if (isPaired && appState.hasPartnerTimeZone && _isNightFor(appState.partnerUtcOffsetMinutes)) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.textf('pulse_partner_night', {'name': user.partnerName ?? l10n.text('partner_fallback')}),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 11,
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                    if (isPaired && !user.isPremium) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.textf('pulse_remaining', {
                          'n': (Limits.freeDailyPulses - appState.pulsesSentToday).clamp(0, Limits.freeDailyPulses),
                        }),
                        style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11, color: AppColors.primaryDark),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Glowing Pulsating Heart
          Semantics(
            button: true,
            label: l10n.text('pulse_heart_a11y'),
            hint: l10n.text(isPaired ? 'thinking_of_you_sub' : 'solo_pulse_hint'),
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('pulse_heart'),
              onTap: _onTapHeart,
              child: ScaleTransition(
                scale: _scaleAnimation,
                child: Opacity(
                  opacity: isPaired ? 1 : 0.45,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.heartGradient,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: _recentlyTapped ? 0.6 : 0.35),
                          blurRadius: _recentlyTapped ? 30 : 20,
                          spreadRadius: _recentlyTapped ? 6 : 2,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Center(child: Icon(Icons.favorite_rounded, color: Colors.white, size: 52)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Ready-made signals (same daily limit as the heart).
          if (isPaired) ...[
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kind in PulseKind.quick)
                  ActionChip(
                    key: Key('pulse_${kind.id}'),
                    // Chip avatarı sıkı bir kareye koyar; ortalanmazsa emoji sol üste kayar.
                    avatar: Center(child: Text(kind.emoji, style: const TextStyle(fontSize: 16, height: 1))),
                    label: Text(l10n.text(kind.labelKey)),
                    onPressed: () => _send(kind),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],

          if (isPaired && appState.partnerPulsesToday > 0) ...[
            Text(
              l10n.textf('pulse_partner_count', {
                'name': user.partnerName ?? l10n.text('partner_fallback'),
                'n': appState.partnerPulsesToday,
              }),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
          ],

          // Son sinyal: yeri baştan ayrılır, ilk gönderimde kart uzayıp alttakileri itmesin.
          Visibility(
            visible: user.lastThinkingOfYou != null,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.flash_on_rounded, color: AppColors.primary, size: 14),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      user.lastThinkingOfYou == null
                          ? ' '
                          : _statusText(l10n, appState, user.partnerName ?? l10n.text('partner')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 12,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
