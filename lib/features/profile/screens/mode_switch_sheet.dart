import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/relationship_mode.dart';
import '../../../core/providers/app_state_provider.dart';

class ModeSwitchSheet extends StatelessWidget {
  const ModeSwitchSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppStateProvider>(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currentMode = appState.currentUser.mode;

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCardBg : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkDivider : AppColors.divider,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            l10n.text('mode_switch_title'),
            style: theme.textTheme.titleLarge?.copyWith(fontSize: 22),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.text('mode_switch_desc'),
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),

          _buildModeTile(
            context: context,
            mode: RelationshipMode.longDistance,
            title: l10n.text('mode_ld_title'),
            desc: l10n.text('mode_ld_desc'),
            icon: Icons.flight_takeoff_rounded,
            isSelected: currentMode == RelationshipMode.longDistance,
            theme: theme,
            isDark: isDark,
            onSelect: () => _confirmAndSwitch(context, RelationshipMode.longDistance),
          ),
          const SizedBox(height: 14),

          _buildModeTile(
            context: context,
            mode: RelationshipMode.coLiving,
            title: l10n.text('mode_cl_title'),
            desc: l10n.text('mode_cl_desc'),
            icon: Icons.home_rounded,
            isSelected: currentMode == RelationshipMode.coLiving,
            theme: theme,
            isDark: isDark,
            onSelect: () => _confirmAndSwitch(context, RelationshipMode.coLiving),
          ),
        ],
      ),
    );
  }

  /// The mode changes for both partners, so ask first; the backend then
  /// tells the partner about it.
  Future<void> _confirmAndSwitch(BuildContext context, RelationshipMode mode) async {
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context);
    final nav = Navigator.of(context);
    if (appState.currentUser.mode == mode) {
      nav.pop();
      return;
    }
    final modeName = mode.title(l10n);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.text('mode_confirm_title')),
        content: Text(l10n.textf(
          appState.currentUser.isPaired ? 'mode_confirm_body_paired' : 'mode_confirm_body',
          {'mode': modeName},
        )),
        // If large text forces the buttons onto two rows, keep a gap between them.
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.text('cancel'))),
          ElevatedButton(
            key: const Key('mode_confirm_btn'),
            style: AppTheme.dialogButtonStyle(),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.text('mode_confirm_btn')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await appState.setRelationshipMode(mode);
    if (nav.mounted) nav.pop();
  }

  Widget _buildModeTile({
    required BuildContext context,
    required RelationshipMode mode,
    required String title,
    required String desc,
    required IconData icon,
    required bool isSelected,
    required ThemeData theme,
    required bool isDark,
    required VoidCallback onSelect,
  }) {
    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? AppColors.primaryDark.withValues(alpha: 0.3) : AppColors.primarySoft)
              : (isDark ? AppColors.darkSurface : AppColors.background),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primary : (isDark ? AppColors.darkDivider : AppColors.divider),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : (isDark ? AppColors.darkCardBg : Colors.white),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: isSelected ? Colors.white : AppColors.textSecondaryOf(context),
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: isSelected ? AppColors.primary : null,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 24),
          ],
        ),
      ),
    );
  }
}
