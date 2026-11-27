import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../localization/app_localizations.dart';
import '../providers/app_state_provider.dart';

/// "Remind" button: a gentle push to the partner who has not answered today's
/// [kind] question yet (`daily`, `quiz` or `whoMore`). Once per day in total.
class NudgeButton extends StatelessWidget {
  final String kind;

  const NudgeButton({super.key, required this.kind});

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppStateProvider>(context);
    if (!appState.currentUser.isPaired) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final canNudge = appState.canNudgeToday;
    return Align(
      alignment: Alignment.center,
      child: OutlinedButton.icon(
        key: Key('nudge_$kind'),
        onPressed: canNudge
            ? () {
                if (!appState.sendNudge(kind)) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.text('nudge_sent'))),
                );
              }
            : null,
        icon: Icon(canNudge ? Icons.notifications_active_outlined : Icons.check_rounded, size: 18),
        label: Text(l10n.text(canNudge ? 'nudge_btn' : 'nudge_used')),
      ),
    );
  }
}
