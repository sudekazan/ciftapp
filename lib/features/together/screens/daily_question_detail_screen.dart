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

class DailyQuestionDetailScreen extends StatefulWidget {
  const DailyQuestionDetailScreen({super.key});

  @override
  State<DailyQuestionDetailScreen> createState() => _DailyQuestionDetailScreenState();
}

class _DailyQuestionDetailScreenState extends State<DailyQuestionDetailScreen> {
  final TextEditingController _answerController = TextEditingController();

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  void _submitAnswer() {
    final text = _answerController.text.trim();
    if (text.isEmpty) return;

    final togetherProvider = Provider.of<TogetherProvider>(context, listen: false);
    togetherProvider.submitMyAnswer(text);

    _answerController.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context).text('dq_answer_saved')),
        backgroundColor: AppColors.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final togetherProvider = Provider.of<TogetherProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final question = togetherProvider.todaysQuestion;
    final user = appState.currentUser;
    final partnerName = user.partnerName ?? l10n.text('partner');
    final isPaired = user.isPaired;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.text('daily_question_title')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Question card
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: isDark ? AppColors.darkCardGradient : AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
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
                    // Both partners share one question per UTC day, so the
                    // local time it changes at is shown instead of a date.
                    child: Text(
                      l10n.textf('dq_next_at', {
                        'time': DateFormat.Hm(appState.currentLanguage).format(
                          DateTime.utc(question.date.year, question.date.month, question.date.day + 1).toLocal(),
                        ),
                      }),
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    question.getQuestion(appState.currentLanguage),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      height: 1.4,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Who answered
            if (question.isRevealed)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.favorite_rounded, color: AppColors.primary, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    l10n.text('dq_revealed'),
                    style: const TextStyle(color: AppColors.primaryDark, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ],
              )
            else if (isPaired)
              Row(
                children: [
                  Expanded(
                    child: _AnswerStatus(
                      initial: user.name,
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
            const SizedBox(height: 16),

            // Answers as chat bubbles: partner left, me right.
            if (question.isRevealed) ...[
              AnswerBubble(text: question.partnerAnswer ?? '', mine: false),
              const SizedBox(height: 10),
              AnswerBubble(text: question.myAnswer ?? '', mine: true),
              const SizedBox(height: 14),
              ReactionBar(target: ReactionTarget.answer, id: question.id),
            ] else if (!isPaired) ...[
              if (question.isMyAnswered) AnswerBubble(text: question.myAnswer ?? '', mine: true) else _answerField(l10n, isDark),
              const SizedBox(height: 16),
              _SoloInviteCard(isDark: isDark),
            ] else if (question.isMyAnswered) ...[
              AnswerBubble(text: question.myAnswer ?? '', mine: true),
              const SizedBox(height: 10),
              _LockedBubble(
                icon: Icons.more_horiz_rounded,
                text: l10n.textf('dq_waiting_partner', {'name': partnerName}),
              ),
              const SizedBox(height: 14),
              const NudgeButton(kind: 'daily'),
            ] else ...[
              _LockedBubble(
                icon: Icons.lock_rounded,
                text: question.isPartnerAnswered
                    ? l10n.textf('dq_partner_answered_hint', {'name': partnerName})
                    : l10n.text('daily_question_locked'),
              ),
              const SizedBox(height: 14),
              _answerField(l10n, isDark),
            ],

            if (togetherProvider.answerStreak > 0) ...[
              const SizedBox(height: 18),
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
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PastQuestionsScreen()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _answerField(AppLocalizations l10n, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          textCapitalization: TextCapitalization.sentences,
          controller: _answerController,
          inputFormatters: TextLimits.max(TextLimits.longText),
          maxLines: 3,
          decoration: InputDecoration(
            hintText: l10n.text('write_your_answer'),
            fillColor: isDark ? AppColors.darkSurface : AppColors.background,
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: _submitAnswer,
          child: Text(l10n.text('dq_send')),
        ),
      ],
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
    final letter = initial.trim().isEmpty ? '?' : initial.trim().characters.first.toUpperCase();
    final secondary = AppColors.textSecondaryOf(context);
    return Row(
      mainAxisAlignment: alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: color,
          child: Text(letter, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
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

/// An answer drawn as a chat bubble: mine on the right, the partner's on the left.
class AnswerBubble extends StatelessWidget {
  final String text;
  final bool mine;

  const AnswerBubble({super.key, required this.text, required this.mine});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg;
    if (isDark) {
      bg = mine ? AppColors.primaryDark.withValues(alpha: 0.35) : AppColors.secondary.withValues(alpha: 0.3);
    } else {
      bg = mine ? AppColors.primarySoft : AppColors.secondarySoft;
    }
    const r = Radius.circular(18);
    const tail = Radius.circular(4);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: r,
              topRight: r,
              bottomLeft: mine ? r : tail,
              bottomRight: mine ? tail : r,
            ),
          ),
          child: Text(
            text.isEmpty ? '-' : text,
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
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
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.divider,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: secondary, size: 18),
            const SizedBox(width: 8),
            Flexible(child: Text(text, style: TextStyle(fontSize: 14, color: secondary, height: 1.35))),
          ],
        ),
      ),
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
