import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/premium/limits.dart';
import '../../../core/premium/premium_gate.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/together_provider.dart';
import '../../../core/providers/reactions_provider.dart';
import '../../../core/widgets/nudge_button.dart';
import '../../../core/widgets/streak_chip.dart';
import '../../../core/widgets/reaction_bar.dart';
import '../../auth/widgets/invite_partner_sheet.dart';
import '../../../core/constants/text_limits.dart';

/// Günün sorusu: cevaplar, tepkiler ve yorumlar tek bir sohbet akışında;
/// cevap ya da yorum yazma alanı ekranın altında.
class DailyQuestionDetailScreen extends StatefulWidget {
  const DailyQuestionDetailScreen({super.key});

  @override
  State<DailyQuestionDetailScreen> createState() => _DailyQuestionDetailScreenState();
}

class _DailyQuestionDetailScreenState extends State<DailyQuestionDetailScreen> {
  final TextEditingController _answerController = TextEditingController();
  final TextEditingController _commentController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _answerController.dispose();
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _submitAnswer() {
    final text = _answerController.text.trim();
    if (text.isEmpty) return;

    final togetherProvider = Provider.of<TogetherProvider>(context, listen: false);
    togetherProvider.submitMyAnswer(text);

    _answerController.clear();
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).text('dq_answer_saved')), backgroundColor: AppColors.primary),
    );
  }

  void _sendComment(ReactionsProvider reactions, String questionId) {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    reactions.setComment(ReactionTarget.answer, questionId, text);
    _commentController.clear();
    FocusScope.of(context).unfocus();
    // Yeni yorum sohbetin sonunda görünsün.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final togetherProvider = Provider.of<TogetherProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final reactions = Provider.of<ReactionsProvider?>(context);
    final l10n = AppLocalizations.of(context);

    final question = togetherProvider.todaysQuestion;
    final user = appState.currentUser;
    final partnerName = user.partnerName ?? l10n.text('partner');
    final myName = user.name;
    final isPaired = user.isPaired;

    final myReaction = reactions?.mine(ReactionTarget.answer, question.id);
    final partnerReaction = reactions?.partners(ReactionTarget.answer, question.id);
    final showReactions = question.isRevealed && isPaired && reactions != null;

    Widget partnerMessage(Widget bubble, {String? badge, String? badgeLabel, String? title}) => _Message(
      name: title ?? partnerName,
      initial: partnerName,
      color: AppColors.secondary,
      mine: false,
      badge: badge,
      badgeLabel: badgeLabel,
      child: bubble,
    );
    Widget myMessage(Widget bubble, {String? badge, String? badgeLabel, String? title}) => _Message(
      name: title ?? l10n.text('you'),
      initial: myName,
      color: AppColors.primary,
      mine: true,
      badge: badge,
      badgeLabel: badgeLabel,
      child: bubble,
    );

    // Bottom bar: write the answer first, then react and comment.
    Widget? bottomBar;
    if (!question.isMyAnswered) {
      bottomBar = _BottomBar(
        child: _ComposerField(
          controller: _answerController,
          hint: l10n.text('write_your_answer'),
          sendLabel: l10n.text('dq_send'),
          sendKey: const Key('dq_send'),
          maxLength: TextLimits.longText,
          onSend: _submitAnswer,
        ),
      );
    } else if (showReactions) {
      bottomBar = _BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _EmojiRow(
              selected: myReaction?.emoji,
              onTap: (emoji) => reactions.toggleEmoji(ReactionTarget.answer, question.id, emoji),
            ),
            // One comment each: once written it is edited by tapping it.
            if (myReaction?.comment == null) ...[
              const SizedBox(height: 10),
              _ComposerField(
                controller: _commentController,
                hint: l10n.text('dq_comment_hint'),
                sendLabel: l10n.text('dq_comment_send'),
                sendKey: const Key('dq_comment_send'),
                maxLength: ReactionsProvider.commentMax,
                onSend: () => _sendComment(reactions, question.id),
              ),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('daily_question_title'))),
      // In the Scaffold's bottom slot snack bars appear above it; padded by
      // the keyboard so it rises with it.
      bottomNavigationBar: bottomBar == null
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: bottomBar,
            ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _QuestionCard(
                    question: question.getQuestion(appState.currentLanguage),
                    // Both partners share one question per UTC day, so the
                    // local time it changes at is shown instead of a date.
                    nextAt: l10n.textf('dq_next_at', {
                      'time': DateFormat.Hm(
                        appState.currentLanguage,
                      ).format(DateTime.utc(question.date.year, question.date.month, question.date.day + 1).toLocal()),
                    }),
                  ),
                  const SizedBox(height: 20),

                  // Who answered
                  if (question.isRevealed)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.favorite_rounded, color: AppColors.primary, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          l10n.text('dq_revealed'),
                          style: TextStyle(
                            color: AppColors.primaryTextOf(context),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  else if (isPaired)
                    Row(
                      children: [
                        Expanded(
                          child: _AnswerStatus(
                            initial: myName,
                            color: AppColors.primary,
                            label: l10n.text('you'),
                            answered: question.isMyAnswered,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _AnswerStatus(
                            initial: partnerName,
                            color: AppColors.secondary,
                            label: partnerName,
                            answered: question.isPartnerAnswered,
                            alignEnd: true,
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 20),

                  // Conversation: partner on the left, me on the right. The
                  // partner reacts to my answer and I react to theirs.
                  if (question.isRevealed) ...[
                    partnerMessage(
                      AnswerBubble(text: question.partnerAnswer ?? '', mine: false, aligned: false),
                      badge: myReaction?.emoji,
                      badgeLabel: myReaction?.emoji == null
                          ? null
                          : l10n.textf('reaction_partner_emoji', {
                              'name': l10n.text('you'),
                              'emoji': myReaction!.emoji!,
                            }),
                    ),
                    const SizedBox(height: 18),
                    myMessage(
                      AnswerBubble(text: question.myAnswer ?? '', mine: true, aligned: false),
                      badge: partnerReaction?.emoji,
                      badgeLabel: partnerReaction?.emoji == null
                          ? null
                          : l10n.textf('reaction_partner_emoji', {
                              'name': partnerName,
                              'emoji': partnerReaction!.emoji!,
                            }),
                    ),
                    if (showReactions && partnerReaction?.comment != null) ...[
                      const SizedBox(height: 18),
                      partnerMessage(
                        _CommentBubble(text: partnerReaction!.comment!, mine: false),
                        title: l10n.textf('dq_partner_comment', {'name': partnerName}),
                      ),
                    ],
                    if (showReactions && myReaction?.comment != null) ...[
                      const SizedBox(height: 18),
                      myMessage(
                        _CommentBubble(
                          key: const Key('dq_my_comment'),
                          text: myReaction!.comment!,
                          mine: true,
                          onTap: () => ReactionBar.editComment(
                            context,
                            reactions,
                            ReactionTarget.answer,
                            question.id,
                            myReaction.comment,
                          ),
                        ),
                        title: l10n.text('dq_my_comment'),
                      ),
                    ],
                  ] else if (!isPaired) ...[
                    if (question.isMyAnswered) ...[
                      myMessage(AnswerBubble(text: question.myAnswer ?? '', mine: true, aligned: false)),
                      const SizedBox(height: 20),
                    ],
                    _SoloInviteCard(isDark: Theme.of(context).brightness == Brightness.dark),
                  ] else if (question.isMyAnswered) ...[
                    myMessage(AnswerBubble(text: question.myAnswer ?? '', mine: true, aligned: false)),
                    const SizedBox(height: 18),
                    partnerMessage(
                      _LockedBubble(
                        icon: Icons.more_horiz_rounded,
                        text: l10n.textf('dq_waiting_partner', {'name': partnerName}),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const NudgeButton(kind: 'daily'),
                  ] else
                    partnerMessage(
                      _LockedBubble(
                        icon: Icons.lock_rounded,
                        text: question.isPartnerAnswered
                            ? l10n.textf('dq_partner_answered_hint', {'name': partnerName})
                            : l10n.text('daily_question_locked'),
                      ),
                    ),

                  if (togetherProvider.answerStreak > 0) ...[
                    const SizedBox(height: 24),
                    Center(child: StreakChip(days: togetherProvider.answerStreak)),
                  ],
                  const SizedBox(height: 28),

                  // Previous questions open in their own screen.
                  Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      key: const Key('dq_archive_row'),
                      leading: const Icon(Icons.history_rounded, color: AppColors.primary),
                      title: Text(
                        l10n.text('dq_archive_row'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondaryOf(context)),
                      onTap: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PastQuestionsScreen())),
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

/// The question on the brand gradient with the time the next one arrives.
class _QuestionCard extends StatelessWidget {
  final String question;
  final String nextAt;

  const _QuestionCard({required this.question, required this.nextAt});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
      decoration: BoxDecoration(
        gradient: isDark ? AppColors.darkCardGradient : AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.2), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              nextAt,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 14),
          const Icon(Icons.format_quote_rounded, color: Colors.white, size: 28),
          const SizedBox(height: 4),
          Text(
            question,
            style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, height: 1.35),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// "You ✓" / "Partner · waiting" with a small initial avatar.
class _AnswerStatus extends StatelessWidget {
  final String initial;
  final Color color;
  final String label;
  final bool answered;
  final bool alignEnd;

  const _AnswerStatus({
    required this.initial,
    required this.color,
    required this.label,
    required this.answered,
    this.alignEnd = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final secondary = AppColors.textSecondaryOf(context);
    return Row(
      mainAxisAlignment: alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        _Avatar(name: initial, color: color, radius: 13),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            answered ? label : '$label · ${l10n.text('dq_waiting_short')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: secondary, fontWeight: FontWeight.w600),
          ),
        ),
        if (answered) ...[
          const SizedBox(width: 4),
          const Icon(Icons.check_circle_rounded, color: AppColors.accentTeal, size: 16),
        ],
      ],
    );
  }
}

/// Initial letter in a colored circle.
class _Avatar extends StatelessWidget {
  final String name;
  final Color color;
  final double radius;

  const _Avatar({required this.name, required this.color, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: color,
        child: Text(
          letter,
          style: TextStyle(color: Colors.white, fontSize: radius, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// One message of the conversation: avatar and name above a bubble, with an
/// optional emoji reaction pinned to the bubble's inner bottom corner.
class _Message extends StatelessWidget {
  final String name;
  final String initial;
  final Color color;
  final bool mine;
  final Widget child;
  final String? badge;
  final String? badgeLabel;

  const _Message({
    required this.name,
    required this.initial,
    required this.color,
    required this.mine,
    required this.child,
    this.badge,
    this.badgeLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final header = <Widget>[
      _Avatar(name: initial, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondaryOf(context)),
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: mine ? header.reversed.toList() : header,
        ),
        const SizedBox(height: 6),
        Padding(
          padding: EdgeInsets.only(bottom: badge == null ? 0 : 12),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              child,
              if (badge != null)
                Positioned(
                  bottom: -14,
                  left: mine ? -8 : null,
                  right: mine ? null : -8,
                  child: Semantics(
                    label: badgeLabel,
                    excludeSemantics: true,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark ? AppColors.darkCardBg : Colors.white,
                        border: Border.all(color: isDark ? AppColors.darkDivider : AppColors.divider),
                        boxShadow: [
                          if (!isDark)
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                        ],
                      ),
                      child: Text(badge!, style: const TextStyle(fontSize: 16)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// An answer drawn as a chat bubble: mine on the right, the partner's on the left.
class AnswerBubble extends StatelessWidget {
  final String text;
  final bool mine;

  /// Aligns itself to its side; off when the parent already places it.
  final bool aligned;

  const AnswerBubble({super.key, required this.text, required this.mine, this.aligned = true});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg;
    if (isDark) {
      bg = mine ? AppColors.primaryDark.withValues(alpha: 0.35) : AppColors.secondary.withValues(alpha: 0.3);
    } else {
      bg = mine ? AppColors.primarySoft : AppColors.secondarySoft;
    }
    const r = Radius.circular(20);
    const tail = Radius.circular(4);
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: mine ? r : tail,
            topRight: mine ? tail : r,
            bottomLeft: r,
            bottomRight: r,
          ),
        ),
        child: Text(
          text.isEmpty ? '-' : text,
          style: TextStyle(
            fontSize: 16,
            height: 1.45,
            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
          ),
        ),
      ),
    );
    if (!aligned) return bubble;
    return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: bubble);
  }
}

/// A comment drawn like a message but outlined, so it reads as a reply to the
/// answers. Mine can be tapped to edit or remove it.
class _CommentBubble extends StatelessWidget {
  final String text;
  final bool mine;
  final VoidCallback? onTap;

  const _CommentBubble({super.key, required this.text, required this.mine, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final accent = mine ? AppColors.primary : AppColors.secondary;
    const r = Radius.circular(20);
    const tail = Radius.circular(4);
    final radius = BorderRadius.only(
      topLeft: mine ? r : tail,
      topRight: mine ? tail : r,
      bottomLeft: r,
      bottomRight: r,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
      child: Semantics(
        button: onTap != null,
        hint: onTap == null ? null : l10n.text('reaction_comment_edit'),
        child: Material(
          color: isDark ? AppColors.darkCardBg : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: accent.withValues(alpha: isDark ? 0.6 : 0.45), width: 1.2),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.45,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Icon(Icons.edit_rounded, size: 16, color: AppColors.textSecondaryOf(context)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grey bubble on the partner's side for a hidden or missing answer.
class _LockedBubble extends StatelessWidget {
  final IconData icon;
  final String text;

  const _LockedBubble({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary = AppColors.textSecondaryOf(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.divider,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(4),
            topRight: Radius.circular(20),
            bottomRight: Radius.circular(20),
            bottomLeft: Radius.circular(20),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: secondary, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(text, style: TextStyle(fontSize: 15, color: secondary, height: 1.4)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bar pinned to the bottom of the screen, above the keyboard.
class _BottomBar extends StatelessWidget {
  final Widget child;

  const _BottomBar({required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCardBg : Colors.white,
        border: Border(top: BorderSide(color: isDark ? AppColors.darkDivider : AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 12, 10), child: child),
      ),
    );
  }
}

/// Rounded text field with a round send button, like a messaging app.
class _ComposerField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final String sendLabel;
  final Key sendKey;
  final int maxLength;
  final VoidCallback onSend;

  const _ComposerField({
    required this.controller,
    required this.hint,
    required this.sendLabel,
    required this.sendKey,
    required this.maxLength,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: TextLimits.max(maxLength),
            minLines: 1,
            maxLines: 5,
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              hintText: hint,
              filled: true,
              fillColor: isDark ? AppColors.darkSurface : AppColors.background,
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: isDark ? AppColors.darkDivider : AppColors.divider),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: isDark ? AppColors.darkDivider : AppColors.divider),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final enabled = value.text.trim().isNotEmpty;
            return IconButton.filled(
              key: sendKey,
              tooltip: sendLabel,
              onPressed: enabled ? onSend : null,
              iconSize: 22,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: isDark ? AppColors.darkSurface : AppColors.divider,
                disabledForegroundColor: AppColors.textSecondaryOf(context),
              ),
              icon: const Icon(Icons.arrow_upward_rounded),
            );
          },
        ),
      ],
    );
  }
}

/// The five reaction emojis; the chosen one is highlighted, tap again to remove.
class _EmojiRow extends StatelessWidget {
  final String? selected;
  final ValueChanged<String> onTap;

  const _EmojiRow({required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // At least a 44 pt touch target; grows with large text so the emoji fits.
    final size = max(44.0, MediaQuery.textScalerOf(context).scale(22) + 20);
    return Wrap(
      alignment: WrapAlignment.spaceEvenly,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final emoji in ReactionsProvider.emojis)
          Semantics(
            button: true,
            selected: selected == emoji,
            label: l10n.text(ReactionBar.emojiNames[emoji]!),
            excludeSemantics: true,
            child: InkWell(
              key: Key('reaction_$emoji'),
              onTap: () => onTap(emoji),
              customBorder: const CircleBorder(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected == emoji
                      ? (isDark ? AppColors.primaryDark.withValues(alpha: 0.4) : AppColors.primarySoft)
                      : Colors.transparent,
                  border: Border.all(color: selected == emoji ? AppColors.primary : Colors.transparent, width: 1.5),
                ),
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 150),
                  scale: selected == emoji ? 1.15 : 1,
                  child: Text(emoji, style: const TextStyle(fontSize: 22)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SoloInviteCard extends StatelessWidget {
  final bool isDark;

  const _SoloInviteCard({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const Icon(Icons.favorite_border_rounded, color: AppColors.primary, size: 32),
          const SizedBox(height: 10),
          Text(
            l10n.text('solo_dq_locked'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => InvitePartnerSheet.show(
              context,
              source: 'daily_question',
              message: l10n.text('solo_dq_sheet'),
            ),
            icon: const Icon(Icons.send_rounded, size: 16),
            label: Text(l10n.text('invite_btn')),
          ),
        ],
      ),
    );
  }
}

/// Answered questions of earlier days, opened from the daily question screen.
class PastQuestionsScreen extends StatelessWidget {
  const PastQuestionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final togetherProvider = Provider.of<TogetherProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final l10n = AppLocalizations.of(context);
    final lang = appState.currentLanguage;
    final isPremium = appState.currentUser.isPremium;
    final archive = togetherProvider.archive(Limits.questionArchiveDays(premium: isPremium));
    final hasLockedArchive = !isPremium &&
        togetherProvider.archive(Limits.premiumQuestionArchiveDays).length > archive.length;
    final secondary = AppColors.textSecondaryOf(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('dq_archive_title'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (archive.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(Icons.history_rounded, color: secondary, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    l10n.text('dq_archive_empty'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: secondary),
                  ),
                ],
              ),
            ),
          for (final pq in archive)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ExpansionTile(
                shape: const Border(),
                title: Text(
                  pq.getQuestion(lang),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  DateFormat('d MMMM yyyy', lang).format(pq.date),
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  AnswerBubble(text: pq.partnerAnswer ?? '', mine: false),
                  const SizedBox(height: 8),
                  AnswerBubble(text: pq.myAnswer ?? '', mine: true),
                ],
              ),
            ),
          if (hasLockedArchive)
            Card(
              child: ListTile(
                leading: const Icon(Icons.lock_rounded, color: AppColors.accentGold),
                title: Text(
                  l10n.textf('archive_locked', {'n': Limits.freeQuestionArchiveDays}),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                trailing: const Icon(Icons.workspace_premium_rounded, color: AppColors.accentGold),
                onTap: () => PremiumGate.openPaywall(context, PaywallSource.questionArchive),
              ),
            ),
        ],
      ),
    );
  }
}
