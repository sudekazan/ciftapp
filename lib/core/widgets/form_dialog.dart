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
  const FormDialog({super.key, required this.title, required this.content, required this.actions, this.icon});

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
              style:
                  theme.dialogTheme.titleTextStyle ??
                  theme.textTheme.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.bold),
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

/// The small heading above a group of choices in a [FormDialog] ("Kategori",
/// "Renk", "Tekrar"...). Text fields carry their own label instead.
class FormSectionLabel extends StatelessWidget {
  const FormSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
    );
  }
}

/// A date or time row in a [FormDialog]. It looks like the text fields next
/// to it (same fill, border, corners and height) so a form reads as one
/// column of fields. [placeholder] shows when nothing is picked yet; [onClear]
/// adds a button that removes an optional value.
class FormPickerTile extends StatelessWidget {
  const FormPickerTile({
    super.key,
    required this.icon,
    required this.text,
    required this.onTap,
    this.placeholder = false,
    this.onClear,
    this.clearTooltip,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final bool placeholder;
  final VoidCallback? onClear;
  final String? clearTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(16);
    return Material(
      color: theme.inputDecorationTheme.fillColor ?? (isDark ? AppColors.darkSurface : Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: isDark ? AppColors.darkDivider : AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 6, onClear == null ? 14 : 4, 6),
            child: Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: placeholder ? AppColors.textSecondaryOf(context) : null,
                    ),
                  ),
                ),
                if (onClear != null)
                  IconButton(
                    tooltip: clearTooltip,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: onClear,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Remove" inside a [FormDialog] for something that already exists (the
/// reunion date, a comment). It sits in the content, under the fields: with a
/// third button among the actions the row no longer fits and stacks.
class FormRemoveButton extends StatelessWidget {
  const FormRemoveButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: AppColors.dangerTextOf(context),
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          onPressed: onPressed,
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          label: Text(label),
        ),
      ),
    );
  }
}
