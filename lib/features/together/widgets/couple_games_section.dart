import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/together_provider.dart';
import '../screens/couple_quiz_screen.dart';
import '../screens/who_more_quiz_screen.dart';

/// "Couple games" on the home screen: the quiz and "Who is more...".
class CoupleGamesSection extends StatelessWidget {
  const CoupleGamesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final togetherProvider = Provider.of<TogetherProvider>(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.text('section_games'),
          style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        // Same height for both cards, whichever has the longer text.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _GameCard(
                  icon: Icons.psychology_rounded,
                  iconColor: AppColors.secondary,
                  iconBackground: AppColors.secondarySoft.withValues(alpha: isDark ? 0.2 : 0.8),
                  title: l10n.text('quiz_how_well'),
                  subtitle: l10n.textf('quiz_card_sub', {'n': togetherProvider.quizPacks.length}),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CoupleQuizScreen())),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GameCard(
                  icon: Icons.people_outline_rounded,
                  iconColor: AppColors.primary,
                  iconBackground: AppColors.primarySoft,
                  title: l10n.text('quiz_who_more'),
                  subtitle: l10n.text('who_more_card_sub'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WhoMoreQuizScreen())),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GameCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _GameCard({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCardBg : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isDark ? AppColors.darkDivider : AppColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: iconBackground, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: iconColor, size: 24),
                ),
                const SizedBox(height: 12),
                Text(title, style: theme.textTheme.titleMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
