import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/together_provider.dart';
import '../../../core/models/daily_question.dart';
import '../../../core/widgets/nudge_button.dart';
import '../widgets/daily_game_widgets.dart';
import '../widgets/solo_compare_banner.dart';

class CoupleQuizScreen extends StatefulWidget {
  const CoupleQuizScreen({super.key});

  @override
  State<CoupleQuizScreen> createState() => _CoupleQuizScreenState();
}

class _CoupleQuizScreenState extends State<CoupleQuizScreen> {
  @override
  Widget build(BuildContext context) {
    final togetherProvider = Provider.of<TogetherProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final premium = appState.currentUser.isPremium;
    final lang = appState.currentLanguage;
    final today = togetherProvider.todaysQuiz(premium: premium);
    final completed = togetherProvider.completedQuiz(premium: premium);
    // Score over every question both answered (all packs).
    final matchCount = togetherProvider.quizMatchCount;
    final bothAnswered = togetherProvider.coupleQuiz.where((q) => q.isBothAnswered).length;
    final partnerName = appState.currentUser.partnerName ?? l10n.text('partner_fallback');

    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('quiz_how_well'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Score Banner
            if (!appState.currentUser.isPaired)
              const SoloCompareBanner(gradient: AppColors.purpleGradient, icon: Icons.stars_rounded)
            else
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(gradient: AppColors.purpleGradient, borderRadius: BorderRadius.circular(24)),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                      child: const Icon(Icons.stars_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.textf('quiz_score', {
                              'p': bothAnswered == 0 ? 0 : ((matchCount / bothAnswered) * 100).round(),
                            }),
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.textf('quiz_score_sub', {'n': matchCount, 'total': bothAnswered}),
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if (today != null) ...[
              Text(
                l10n.text('daily_game_today'),
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              _quizCard(context, today, togetherProvider.packTitleOf(today.id, lang) ?? '', partnerName),
              DailyGameHint(revealed: today.isBothAnswered, answered: today.mySelectedIndex != null),
              if (today.mySelectedIndex != null && !today.isBothAnswered) const NudgeButton(kind: 'quiz'),
            ] else
              const DailyGameAllDone(),
            if (!premium) ...[const SizedBox(height: 12), const DailyGamePremiumHint()],
            if (completed.isNotEmpty) ...[
              const SizedBox(height: 12),
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    l10n.textf('daily_game_completed', {'n': completed.length}),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  children: completed
                      .map((q) => _quizCard(context, q, togetherProvider.packTitleOf(q.id, lang) ?? '', partnerName))
                      .toList(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _quizCard(BuildContext context, QuizQuestion q, String label, String partnerName) {
    final togetherProvider = Provider.of<TogetherProvider>(context, listen: false);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final questionText = appState.currentLanguage == 'en' ? q.questionEn : q.questionTr;
    final options = appState.currentLanguage == 'en' ? q.optionsEn : q.optionsTr;

    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: TextStyle(color: AppColors.primaryTextOf(context), fontWeight: FontWeight.bold, fontSize: 12),
                ),
                if (q.isMatch)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.accentTeal.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.favorite_rounded, color: AppColors.accentTeal, size: 12),
                        SizedBox(width: 4),
                        Text(
                          l10n.text('quiz_matched'),
                          style: TextStyle(color: AppColors.accentTealTextOf(context), fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(questionText, style: theme.textTheme.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),

            // Options
            ...options.asMap().entries.map((opt) {
              final optIndex = opt.key;
              final optText = opt.value;
              final isMyChoice = q.mySelectedIndex == optIndex;
              // The partner's answer stays hidden until I have answered too.
              final isPartnerChoice = q.mySelectedIndex != null && q.partnerSelectedIndex == optIndex;

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: isMyChoice
                      ? (isDark ? AppColors.primaryDark.withValues(alpha: 0.4) : AppColors.primarySoft)
                      : (isDark ? AppColors.darkSurface : AppColors.background),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isMyChoice ? AppColors.primary : Colors.transparent),
                ),
                child: ListTile(
                  dense: true,
                  onTap: q.isBothAnswered ? null : () => togetherProvider.answerQuizQuestion(q.id, optIndex),
                  title: Text(
                    optText,
                    style: TextStyle(
                      fontWeight: isMyChoice ? FontWeight.bold : FontWeight.normal,
                      color: isMyChoice ? AppColors.primary : null,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isMyChoice)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(6)),
                          child: Text(
                            l10n.text('you'),
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      if (isPartnerChoice) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.secondary, borderRadius: BorderRadius.circular(6)),
                          child: Text(
                            partnerName,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
