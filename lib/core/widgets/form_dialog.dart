import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// The dialog used to add or edit something (event, task, memory day, dream,
/// note...).
///
/// AlertDialog sizes itself to its content's natural width, and a text field's
/// natural width is the width of the text typed in it, so the dialog grew wider
/// while the user typed. Here the width is fixed: the screen width minus the
/// margins, at most [maxContentWidth].
class FormDialog extends StatelessWidget {
  const FormDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.icon,
  });

  final String title;
  final IconData? icon;
  final Widget content;

  /// Usually `dialogActions([...])`.
  final List<Widget> actions;

  static const double maxContentWidth = 400;
  static const double _horizontalInset = 20;
  static const double _horizontalPadding = 22;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final width = math.min(screenWidth - 2 * (_horizontalInset + _horizontalPadding), maxContentWidth);

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: _horizontalInset, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titlePadding: const EdgeInsets.fromLTRB(_horizontalPadding, 22, _horizontalPadding, 0),
      contentPadding: const EdgeInsets.fromLTRB(_horizontalPadding, 18, _horizontalPadding, 8),
      actionsPadding: const EdgeInsets.fromLTRB(_horizontalPadding, 8, _horizontalPadding, 18),
      title: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: width,
        child: SingleChildScrollView(child: content),
      ),
      actions: actions,
    );
  }
}
