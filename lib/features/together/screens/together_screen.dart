import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/together_provider.dart';
import 'couple_quiz_screen.dart';
import 'daily_question_detail_screen.dart';
import 'who_more_quiz_screen.dart';
import '../../../core/widgets/undo_snackbar.dart';
import '../../../core/widgets/empty_state_card.dart';
import '../../../core/widgets/star_rating.dart';
import '../../../core/models/daily_question.dart';
import '../../../core/constants/text_limits.dart';

class TogetherScreen extends StatelessWidget {
  const TogetherScreen({super.key});

  /// Platform values are stored as entered; only "Sinema" needs translating.
  /// An empty platform means none was chosen (the field is optional).
  static String _platformLabel(AppLocalizations l10n, String platform) =>
      platform == 'Sinema' ? l10n.text('platform_cinema') : platform;

  static String _watchSubtitle(AppLocalizations l10n, WatchlistItem item) {
    final addedBy = l10n.textf('added_by', {'name': item.addedBy});
    return item.platform.isEmpty ? addedBy : '${_platformLabel(l10n, item.platform)} • $addedBy';
  }

  static const _platforms = ['Netflix', 'Prime Video', 'BluTV', 'MUBI', 'Sinema'];

  /// Adds a title, or edits [editing] (also its note and this user's rating).
  void _showAddWatchlistDialog(BuildContext context, {WatchlistItem? editing}) {
    final l10n = AppLocalizations.of(context);
    final titleController = TextEditingController(text: editing?.title ?? '');
    final noteController = TextEditingController(text: editing?.note ?? '');
    String type = editing?.type == 'series' ? 'series' : 'movie';
    String platform = _platforms.contains(editing?.platform) ? editing!.platform : '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            title: Text(l10n.text(editing == null ? 'add_to_watchlist' : 'watch_edit_title')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    textCapitalization: TextCapitalization.sentences,
                    controller: titleController,
                    inputFormatters: TextLimits.max(TextLimits.title),
                    decoration: InputDecoration(labelText: l10n.text('watch_title_label')),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: type,
                          decoration: InputDecoration(labelText: l10n.text('watch_type_label')),
                          items: [
                            DropdownMenuItem(value: 'movie', child: Text(l10n.text('watch_type_movie'))),
                            DropdownMenuItem(value: 'series', child: Text(l10n.text('watch_type_series'))),
                          ],
                          onChanged: (val) {
                            if (val != null) setModalState(() => type = val);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: platform,
                          decoration: InputDecoration(labelText: l10n.text('watch_platform_label')),
                          items: [
                            DropdownMenuItem(value: '', child: Text(l10n.text('platform_none'))),
                            DropdownMenuItem(value: 'Netflix', child: Text('Netflix')),
                            DropdownMenuItem(value: 'Prime Video', child: Text('Prime')),
                            DropdownMenuItem(value: 'BluTV', child: Text('BluTV')),
                            DropdownMenuItem(value: 'MUBI', child: Text('MUBI')),
                            DropdownMenuItem(value: 'Sinema', child: Text(l10n.text('platform_cinema'))),
                          ],
                          onChanged: (val) {
                            if (val != null) setModalState(() => platform = val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: noteController,
                    inputFormatters: TextLimits.max(TextLimits.longText),
                    maxLines: 2,
                    minLines: 1,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: l10n.text('watch_note_label')),
                  ),
                  if (editing != null) ...[
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        l10n.text('watch_my_rating'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Consumer<TogetherProvider>(
                      builder: (context, together, _) {
                        final current = together.watchlist.where((w) => w.id == editing.id).firstOrNull;
                        final stars = current == null ? 0 : together.myRating(current);
                        return StarRating(
                          value: stars,
                          onChanged: (n) => together.rateWatchlistItem(editing.id, n == stars ? 0 : n),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.text('cancel'))),
              ElevatedButton(
                onPressed: () {
                  final title = titleController.text.trim();
                  if (title.isEmpty) return;
                  final together = Provider.of<TogetherProvider>(context, listen: false);
                  final note = noteController.text.trim().isEmpty ? null : noteController.text.trim();
                  if (editing == null) {
                    final appState = Provider.of<AppStateProvider>(context, listen: false);
                    together.addWatchlistItem(
                      title,
                      type: type,
                      platform: platform,
                      note: note,
                      addedBy: appState.currentUser.name,
                    );
                  } else {
                    together.updateWatchlistItem(editing.id, title: title, type: type, platform: platform, note: note);
                  }
                  Navigator.pop(ctx);
                },
                child: Text(l10n.text(editing == null ? 'add' : 'save')),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final togetherProvider = Provider.of<TogetherProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final question = togetherProvider.todaysQuestion;
    final watchlist = togetherProvider.watchlist;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('together_title'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Daily Question Hero Box
            MergeSemantics(
              child: Semantics(
                button: true,
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DailyQuestionDetailScreen()));
                  },
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: isDark ? AppColors.darkCardGradient : AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Wraps to a second line at large text sizes instead of overflowing.
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.help_outline_rounded, color: Colors.white, size: 18),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  l10n.text('daily_question_title'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                l10n.text(question.isRevealed ? 'dq_status_revealed' : 'dq_status_waiting'),
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          question.getQuestion(appState.currentLanguage),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                        if (appState.currentUser.isPaired && togetherProvider.answerStreak > 0) ...[
                          const SizedBox(height: 10),
                          Text(
                            '🔥 ${l10n.textf('streak_days', {'n': togetherProvider.answerStreak})}',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              l10n.text('dq_details'),
                              style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                            SizedBox(width: 4),
                            Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Section 1: Couple Games
            Text(
              l10n.text('section_games'),
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        onTap: () {
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CoupleQuizScreen()));
                        },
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
                                decoration: BoxDecoration(
                                  color: AppColors.secondarySoft.withValues(alpha: isDark ? 0.2 : 0.8),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.psychology_rounded, color: AppColors.secondary, size: 24),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l10n.text('quiz_how_well'),
                                style: theme.textTheme.titleMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.textf('quiz_card_sub', {'n': togetherProvider.quizPacks.length}),
                                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                Expanded(
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        onTap: () {
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WhoMoreQuizScreen()));
                        },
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
                                decoration: BoxDecoration(
                                  color: AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.people_outline_rounded, color: AppColors.primary, size: 24),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l10n.text('quiz_who_more'),
                                style: theme.textTheme.titleMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.text('who_more_card_sub'),
                                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 28),

            // Section 2: Shared Watchlist
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    l10n.text('section_watchlist'),
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.primary),
                  tooltip: l10n.text('add_to_watchlist'),
                  onPressed: () => _showAddWatchlistDialog(context),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (watchlist.isEmpty)
              EmptyStateCard(
                icon: Icons.movie_filter_rounded,
                title: l10n.text('watchlist_empty_title'),
                message: l10n.text('watchlist_empty_body'),
                actionLabel: l10n.text('watchlist_empty_btn'),
                onAction: () => _showAddWatchlistDialog(context),
              ),

            ...watchlist.map(
              (item) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => _showAddWatchlistDialog(context, editing: item),
                  leading: IconButton(
                    tooltip: l10n.textf(item.isWatched ? 'a11y_mark_not_watched' : 'a11y_mark_watched', {
                      'title': item.title,
                    }),
                    icon: Icon(
                      item.isWatched ? Icons.check_circle_rounded : Icons.play_circle_outline_rounded,
                      color: item.isWatched ? AppColors.accentTeal : AppColors.primary,
                      size: 26,
                    ),
                    onPressed: () => togetherProvider.toggleWatchlistItem(item.id),
                  ),
                  title: Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: item.isWatched ? TextDecoration.lineThrough : null,
                      color: item.isWatched ? AppColors.textSecondaryOf(context) : null,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _watchSubtitle(l10n, item),
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (togetherProvider.myRating(item) > 0 || togetherProvider.partnerRating(item) > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            [
                              if (togetherProvider.myRating(item) > 0)
                                l10n.textf('watch_rating_me', {'n': togetherProvider.myRating(item)}),
                              if (togetherProvider.partnerRating(item) > 0)
                                l10n.textf('watch_rating_partner', {
                                  'name': appState.currentUser.partnerName ?? l10n.text('partner_fallback'),
                                  'n': togetherProvider.partnerRating(item),
                                }),
                            ].join(' · '),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      if (item.note != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '“${item.note!}”',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                          ),
                        ),
                    ],
                  ),
                  trailing: IconButton(
                    tooltip: l10n.text('delete'),
                    icon: Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.textSecondaryOf(context)),
                    onPressed: () {
                      final removed = togetherProvider.deleteWatchlistItem(item.id);
                      if (removed != null) {
                        showUndoSnackBar(context, () => togetherProvider.restoreWatchlistItem(removed));
                      }
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
