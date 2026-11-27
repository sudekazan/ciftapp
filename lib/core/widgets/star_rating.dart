import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../localization/app_localizations.dart';

/// 1–5 stars; tapping a star sets the value.
class StarRating extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const StarRating({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      children: [
        for (var n = 1; n <= 5; n++)
          IconButton(
            key: Key('star_$n'),
            tooltip: l10n.textf('a11y_stars', {'n': n}),
            isSelected: n <= value,
            onPressed: () => onChanged(n),
            icon: Icon(
              n <= value ? Icons.star_rounded : Icons.star_outline_rounded,
              color: n <= value ? AppColors.accentGold : AppColors.textSecondaryOf(context),
              size: 30,
            ),
          ),
      ],
    );
  }
}
