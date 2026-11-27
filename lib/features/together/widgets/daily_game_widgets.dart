import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/premium/premium_gate.dart';

/// Explains how today's question of a game works under its card.
class DailyGameHint extends StatelessWidget {
  const DailyGameHint({super.key, required this.revealed, required this.answered});

  /// Both partners answered.
  final bool revealed;

  /// This user answered.
  final bool answered;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final key = revealed
        ? 'daily_game_hint_revealed'
        : answered
            ? 'daily_game_hint_waiting'
            : 'daily_game_hint_open';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            revealed ? Icons.event_available_rounded : Icons.schedule_rounded,
            size: 16,
            color: AppColors.textSecondaryOf(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              l10n.text(key),
              style: TextStyle(fontSize: 12, height: 1.35, color: AppColors.textSecondaryOf(context)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Every available question has been answered by both partners.
class DailyGameAllDone extends StatelessWidget {
  const DailyGameAllDone({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const Icon(Icons.emoji_events_rounded, color: AppColors.accentGold, size: 28),
            const SizedBox(width: 12),
            Expanded(child: Text(l10n.text('daily_game_all_done'), style: const TextStyle(height: 1.35))),
          ],
        ),
      ),
    );
  }
}

/// Free couples only get the starter pack; premium mixes in every pack.
class DailyGamePremiumHint extends StatelessWidget {
  const DailyGamePremiumHint({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => PremiumGate.openPaywall(context, PaywallSource.questionPack),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.accentGold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.workspace_premium_rounded, color: AppColors.accentGold, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(l10n.text('daily_game_premium_hint'), style: const TextStyle(fontSize: 12.5))),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}
