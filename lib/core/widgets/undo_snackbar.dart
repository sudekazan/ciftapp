import 'package:flutter/material.dart';
import '../localization/app_localizations.dart';

/// "Deleted · Undo" message after removing a shared item (it disappears for
/// the partner too, so a mistaken tap must be easy to take back).
void showUndoSnackBar(BuildContext context, VoidCallback onUndo, {String? message}) {
  final l10n = AppLocalizations.of(context);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message ?? l10n.text('item_deleted')),
      duration: const Duration(seconds: 6),
      // A SnackBar with an action stays until tapped unless told otherwise.
      persist: false,
      action: SnackBarAction(label: l10n.text('undo'), onPressed: onUndo),
    ));
}
