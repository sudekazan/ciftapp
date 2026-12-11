import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants/app_colors.dart';
import '../theme/app_theme.dart';
import '../localization/app_localizations.dart';
import '../providers/app_state_provider.dart';
import '../providers/reactions_provider.dart';
import 'dialog_actions.dart';

/// Emoji reactions and a short comment under a memory, a love note or a
/// daily question answer. Shows the partner's reaction and lets this user
/// pick one emoji (tap again to remove) and write one comment.
class ReactionBar extends StatelessWidget {
  final ReactionTarget target;
  final String id;

  /// Only shows the partner's reaction (e.g. the author of a love note).
  final bool readOnly;

  const ReactionBar({super.key, required this.target, required this.id, this.readOnly = false});

  /// Erişilebilirlik adları (ekran okuyucu) için çeviri anahtarları.
  static const emojiNames = {
    '❤️': 'reaction_heart',
    '😂': 'reaction_laugh',
    '🥹': 'reaction_moved',
    '😍': 'reaction_love',
    '🔥': 'reaction_fire',
  };

  @override
  Widget build(BuildContext context) {
    final reactions = Provider.of<ReactionsProvider?>(context);
    final paired = Provider.of<AppStateProvider>(context).currentUser.isPaired;
    if (reactions == null || !paired) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mine = reactions.mine(target, id);
    final partner = reactions.partners(target, id);
    final partnerName = Provider.of<AppStateProvider>(context).currentUser.partnerName ?? l10n.text('partner_fallback');
    // At least a 44 pt touch target; grows with large text so the emoji fits.
    final emojiSize = max(44.0, MediaQuery.textScalerOf(context).scale(20) + 20);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (partner != null) ...[
          _Bubble(
            label: partner.emoji == null
                ? l10n.textf('reaction_partner_label', {'name': partnerName})
                : l10n.textf('reaction_partner_emoji', {'name': partnerName, 'emoji': partner.emoji!}),
            comment: partner.comment,
            isDark: isDark,
          ),
          if (!readOnly) const SizedBox(height: 10),
        ],
        if (!readOnly) Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final emoji in ReactionsProvider.emojis)
              Semantics(
                button: true,
                selected: mine?.emoji == emoji,
                label: l10n.text(emojiNames[emoji]!),
                excludeSemantics: true,
                child: InkWell(
                  key: Key('reaction_$emoji'),
                  onTap: () => reactions.toggleEmoji(target, id, emoji),
                  customBorder: const CircleBorder(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    // Fixed square: with only a min size plus alignment the
                    // circle stretched to the full row and the emojis stacked.
                    width: emojiSize,
                    height: emojiSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: mine?.emoji == emoji
                          ? (isDark ? AppColors.primaryDark.withValues(alpha: 0.4) : AppColors.primarySoft)
                          : Colors.transparent,
                      border: Border.all(
                        color: mine?.emoji == emoji ? AppColors.primary : (isDark ? AppColors.darkDivider : AppColors.divider),
                      ),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 20)),
                  ),
                ),
              ),
            TextButton.icon(
              key: const Key('reaction_comment'),
              onPressed: () => editComment(context, reactions, target, id, mine?.comment),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
              label: Text(l10n.text(mine?.comment == null ? 'reaction_comment_add' : 'reaction_comment_edit')),
            ),
          ],
        ),
        if (!readOnly && mine?.comment != null) ...[
          const SizedBox(height: 6),
          Text(
            l10n.textf('reaction_my_comment', {'text': mine!.comment!}),
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondaryOf(context), fontSize: 12),
          ),
        ],
      ],
    );
  }

  /// Yorum yazma / düzenleme / kaldırma penceresi.
  static Future<void> editComment(
    BuildContext context,
    ReactionsProvider reactions,
    ReactionTarget target,
    String id,
    String? current,
  ) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: current ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.text('reaction_comment_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: ReactionsProvider.commentMax,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.text('reaction_comment_label')),
            ),
            // Inside the content, not among the actions: three buttons do
            // not fit in one row and the dialog stacked them.
            if (current != null)
              TextButton.icon(
                key: const Key('reaction_comment_remove'),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                onPressed: () => Navigator.pop(ctx, ''),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(l10n.text('reaction_comment_remove')),
              ),
          ],
        ),
        actions: dialogActions([
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.text('cancel'))),
          ElevatedButton(
            style: AppTheme.dialogButtonStyle(),
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(l10n.text('reaction_comment_save')),
          ),
        ]),
      ),
    );
    controller.dispose();
    if (result != null) reactions.setComment(target, id, result);
  }
}

class _Bubble extends StatelessWidget {
  final String label;
  final String? comment;
  final bool isDark;

  const _Bubble({required this.label, required this.comment, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 13)),
          if (comment != null) ...[
            const SizedBox(height: 4),
            Text(comment!, style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14, height: 1.35)),
          ],
        ],
      ),
    );
  }
}
