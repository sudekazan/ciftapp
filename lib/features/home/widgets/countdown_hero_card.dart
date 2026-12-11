import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/user_model.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/memories_provider.dart';
import '../../memories/screens/add_memory_screen.dart';
import '../../../core/constants/text_limits.dart';
import '../../../core/widgets/dialog_actions.dart';

class CountdownHeroCard extends StatefulWidget {
  final VoidCallback? onOpenPlans;
  const CountdownHeroCard({super.key, this.onOpenPlans});

  @override
  State<CountdownHeroCard> createState() => _CountdownHeroCardState();
}

class _CountdownHeroCardState extends State<CountdownHeroCard> {
  AppLocalizations get _t => AppLocalizations.of(context);
  late Timer _timer;

  static const _dismissedKey = 'ciftapp_reunion_memory_dismissed';

  /// How long after the reunion the "add a memory" suggestion is shown.
  static const suggestionDays = 7;

  /// The reunion (ISO) whose memory suggestion was closed.
  String? _dismissedReunion;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _dismissedReunion = prefs.getString(_dismissedKey));
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  /// Within [suggestionDays] after the reunion, until closed or a memory of
  /// that day (or later) was added.
  bool _shouldSuggestMemory(DateTime reunion) {
    if (_dismissedReunion == reunion.toIso8601String()) return false;
    final now = DateTime.now();
    if (now.difference(reunion) > const Duration(days: suggestionDays)) return false;
    final day = DateTime(reunion.year, reunion.month, reunion.day);
    final memories = Provider.of<MemoriesProvider>(context).memories;
    return !memories.any((m) => !m.date.isBefore(day));
  }

  Future<void> _dismissSuggestion(DateTime reunion) async {
    setState(() => _dismissedReunion = reunion.toIso8601String());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dismissedKey, reunion.toIso8601String());
  }

  void _showEditReunionDialog(BuildContext context, UserModel user) {
    final saved = user.nextReunionDate;
    // Geçmiş bir tarih tarih seçicinin alt sınırının (bugün) altında kalır, o yüzden ileri bir tarihle başla.
    DateTime selectedDate = (saved != null && saved.isAfter(DateTime.now()))
        ? saved
        : DateTime.now().add(const Duration(days: 14));
    final locController = TextEditingController(text: user.reunionLocation ?? '');
    final appState = Provider.of<AppStateProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.flight_takeoff_rounded, color: AppColors.primary, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t.text('reunion_edit_title'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  textCapitalization: TextCapitalization.words,
                  controller: locController,
                  inputFormatters: TextLimits.max(TextLimits.place),
                  decoration: InputDecoration(
                    labelText: _t.text('reunion_place_label'),
                    prefixIcon: Icon(Icons.location_on_outlined, color: AppColors.primary),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _t.text('reunion_datetime_label'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ListTile(
                  tileColor: isDark ? AppColors.darkSurface : AppColors.primarySoft,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  leading: const Icon(Icons.calendar_month_rounded, color: AppColors.primary),
                  title: Text(
                    DateFormat('d MMMM yyyy, HH:mm', Localizations.localeOf(context).languageCode).format(selectedDate),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  trailing: const Icon(Icons.edit_calendar_rounded, size: 18, color: AppColors.primary),
                  onTap: () async {
                    final pickedDate = await showDatePicker(
                      context: context,
                      initialDate: selectedDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                    );
                    if (pickedDate != null && context.mounted) {
                      final pickedTime = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.fromDateTime(selectedDate),
                      );
                      if (pickedTime != null) {
                        setModalState(() {
                          selectedDate = DateTime(
                            pickedDate.year,
                            pickedDate.month,
                            pickedDate.day,
                            pickedTime.hour,
                            pickedTime.minute,
                          );
                        });
                      }
                    }
                  },
                ),
                // Inside the content, not among the actions: three buttons do
                // not fit in one row and the dialog stacked them.
                if (user.nextReunionDate != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    key: const Key('reunion_remove'),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    onPressed: () async {
                      await appState.clearReunion();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(_t.text('reunion_remove')),
                  ),
                ],
              ],
            ),
            actions: dialogActions([
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t.text('cancel'))),
              ElevatedButton(
                style: AppTheme.dialogButtonStyle(),
                onPressed: () async {
                  await appState.updateReunion(
                    date: selectedDate,
                    location: locController.text.trim().isEmpty
                        ? _t.text('reunion_default_place')
                        : locController.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(_t.text('save')),
              ),
            ]),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppStateProvider>(context);
    final user = appState.currentUser;
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final nextReunion = user.nextReunionDate;
    final hasPassed = nextReunion != null && !nextReunion.isAfter(DateTime.now());
    if (nextReunion == null || hasPassed) {
      final card = Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCardBg : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: isDark ? AppColors.darkDivider : AppColors.divider),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.flight_land_rounded, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.text('next_reunion'),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _t.text(hasPassed ? 'reunion_passed' : 'reunion_none'),
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _showEditReunionDialog(context, user),
              child: Text(_t.text('reunion_set_date'), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      final reunion = nextReunion;
      if (reunion == null || !_shouldSuggestMemory(reunion)) return card;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ReunionMemorySuggestion(
            onAdd: () => openAddMemory(
              context,
              title: _t.text('reunion_memory_default_title'),
              location: user.reunionLocation,
              date: reunion,
            ),
            onDismiss: () => _dismissSuggestion(reunion),
          ),
          const SizedBox(height: 12),
          card,
        ],
      );
    }

    final targetDate = nextReunion;
    final diff = targetDate.difference(DateTime.now());

    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;
    final seconds = diff.inSeconds % 60;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCardBg : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? AppColors.darkDivider : AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.flight_land_rounded, color: AppColors.primary, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.text('next_reunion'),
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  user.reunionLocation ?? _t.text('reunion_default_place'),
                                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 4),
                              // The date button next to it has the label.
                              ExcludeSemantics(
                                child: GestureDetector(
                                  onTap: () => _showEditReunionDialog(context, user),
                                  child: const Icon(Icons.edit_note_rounded, size: 16, color: AppColors.primary),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_calendar_rounded, size: 20, color: AppColors.primary),
                tooltip: _t.text('reunion_change_date'),
                onPressed: () => _showEditReunionDialog(context, user),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Countdown Units: one sentence for screen readers instead of a
          // number that changes every second.
          Semantics(
            label: _t.textf('a11y_reunion_left', {'d': days, 'h': hours}),
            excludeSemantics: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildUnitBox(theme, isDark, '$days', _t.text('unit_days')),
                _buildColon(theme),
                _buildUnitBox(theme, isDark, hours.toString().padLeft(2, '0'), _t.text('unit_hours')),
                _buildColon(theme),
                _buildUnitBox(theme, isDark, minutes.toString().padLeft(2, '0'), _t.text('unit_minutes')),
                _buildColon(theme),
                _buildUnitBox(theme, isDark, seconds.toString().padLeft(2, '0'), _t.text('unit_seconds')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnitBox(ThemeData theme, bool isDark, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.primarySoft,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColon(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        ':',
        style: TextStyle(color: AppColors.primary.withValues(alpha: 0.6), fontSize: 20, fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// After a reunion: "Add a memory from this reunion".
class _ReunionMemorySuggestion extends StatelessWidget {
  final VoidCallback onAdd;
  final VoidCallback onDismiss;

  const _ReunionMemorySuggestion({required this.onAdd, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCardBg : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.add_a_photo_rounded, color: AppColors.primary, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.text('reunion_memory_title'),
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(l10n.text('reunion_memory_sub'), style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12)),
                const SizedBox(height: 6),
                TextButton(
                  key: const Key('reunion_memory_add'),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                  onPressed: onAdd,
                  child: Text(l10n.text('reunion_memory_btn'), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.text('close'),
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, color: AppColors.textSecondaryOf(context)),
          ),
        ],
      ),
    );
  }
}
