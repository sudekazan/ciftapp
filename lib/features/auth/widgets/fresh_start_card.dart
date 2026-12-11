import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/widgets/dialog_actions.dart';

/// Shown instead of the invite code after the partner left: a new partner
/// would see everything kept in this space, so the user decides first.
class FreshStartCard extends StatefulWidget {
  const FreshStartCard({super.key, this.onLight = true});

  /// `false` when placed on the coloured home header (white text).
  final bool onLight;

  @override
  State<FreshStartCard> createState() => _FreshStartCardState();
}

class _FreshStartCardState extends State<FreshStartCard> {
  bool _busy = false;

  Future<void> _resume(bool keepContent) async {
    final l10n = AppLocalizations.of(context);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    if (!keepContent) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.text('fresh_start_confirm_title')),
          content: Text(l10n.text('fresh_start_confirm_body')),
          actions: dialogActions([
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.text('cancel'))),
            ElevatedButton(
              style: AppTheme.dialogButtonStyle(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.text('fresh_start_confirm_btn')),
            ),
          ]),
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      await appState.resumeInvites(keepContent: keepContent);
      messenger.showSnackBar(SnackBar(content: Text(l10n.text('fresh_start_done'))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.text('unpair_failed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textColor = widget.onLight ? null : Colors.white;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: widget.onLight ? AppColors.primarySoft : Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.text('fresh_start_title'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textColor),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.text('fresh_start_body'),
            style: TextStyle(fontSize: 13, height: 1.35, color: textColor),
          ),
          const SizedBox(height: 12),
          if (_busy)
            const Center(child: CircularProgressIndicator())
          else ...[
            ElevatedButton(
              onPressed: () => _resume(true),
              child: Text(l10n.text('fresh_start_keep')),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _resume(false),
              style: TextButton.styleFrom(foregroundColor: widget.onLight ? Colors.redAccent : Colors.white),
              child: Text(l10n.text('fresh_start_clean')),
            ),
          ],
        ],
      ),
    );
  }
}
