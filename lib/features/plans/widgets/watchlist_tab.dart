import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/constants/text_limits.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/daily_question.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/together_provider.dart';
import '../../../core/widgets/empty_state_card.dart';
import '../../../core/widgets/star_rating.dart';
import '../../../core/widgets/undo_snackbar.dart';
import '../../../core/widgets/dialog_actions.dart';
import '../../../core/widgets/form_dialog.dart';

/// Ortak film / dizi listesi: Planlar ekranının dördüncü sekmesi.
/// Veriler [TogetherProvider] içinde (`couples/{id}/watchlist`).
class WatchlistTab extends StatelessWidget {
  const WatchlistTab({super.key});

  /// Adds a title, or edits [editing] (also its note and this user's rating).
  static void showEditor(BuildContext context, {WatchlistItem? editing}) {
    final l10n = AppLocalizations.of(context);
    final titleController = TextEditingController(text: editing?.title ?? '');
    final noteController = TextEditingController(text: editing?.note ?? '');
    String type = editing?.type == 'series' ? 'series' : 'movie';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return FormDialog(
            icon: Icons.movie_rounded,
            title: l10n.text(editing == null ? 'add_to_watchlist' : 'watch_edit_title'),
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
                  DropdownButtonFormField<String>(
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
            actions: dialogActions([
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.text('cancel'))),
              ElevatedButton(
                style: AppTheme.dialogButtonStyle(),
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
                      note: note,
                      addedBy: appState.currentUser.name,
                    );
                  } else {
                    together.updateWatchlistItem(
                      editing.id,
                      title: title,
                      type: type,
                      platform: editing.platform, // no longer chosen; kept as it was
                      note: note,
                    );
                  }
                  Navigator.pop(ctx);
                },
                child: Text(l10n.text(editing == null ? 'add' : 'save')),
              ),
            ]),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final together = Provider.of<TogetherProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final l10n = AppLocalizations.of(context);
    final watchlist = together.watchlist;

    if (watchlist.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
        children: [
          EmptyStateCard(
            icon: Icons.movie_filter_rounded,
            title: l10n.text('watchlist_empty_title'),
            message: l10n.text('watchlist_empty_body'),
            actionLabel: l10n.text('watchlist_empty_btn'),
            onAction: () => showEditor(context),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      itemCount: watchlist.length,
      itemBuilder: (context, index) {
        final item = watchlist[index];
        final myRating = together.myRating(item);
        final partnerRating = together.partnerRating(item);
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => showEditor(context, editing: item),
            leading: IconButton(
              tooltip: l10n.textf(item.isWatched ? 'a11y_mark_not_watched' : 'a11y_mark_watched', {
                'title': item.title,
              }),
              icon: Icon(
                item.isWatched ? Icons.check_circle_rounded : Icons.play_circle_outline_rounded,
                color: item.isWatched ? AppColors.accentTeal : AppColors.primary,
                size: 26,
              ),
              onPressed: () => together.toggleWatchlistItem(item.id),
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
                  l10n.textf('added_by', {'name': item.addedBy}),
                  style: const TextStyle(fontSize: 12),
                ),
                if (myRating > 0 || partnerRating > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      [
                        if (myRating > 0) l10n.textf('watch_rating_me', {'n': myRating}),
                        if (partnerRating > 0)
                          l10n.textf('watch_rating_partner', {
                            'name': appState.currentUser.partnerName ?? l10n.text('partner_fallback'),
                            'n': partnerRating,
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
                final removed = together.deleteWatchlistItem(item.id);
                if (removed != null) {
                  showUndoSnackBar(context, () => together.restoreWatchlistItem(removed));
                }
              },
            ),
          ),
        );
      },
    );
  }
}
