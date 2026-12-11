import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/plans_provider.dart';
import '../../../core/widgets/undo_snackbar.dart';
import '../../../core/models/plan_item.dart';
import '../../../core/constants/text_limits.dart';
import '../widgets/watchlist_tab.dart';
import '../../../core/widgets/dialog_actions.dart';

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  /// Sub tabs, in order.
  static const calendarTab = 0, tasksTab = 1, shoppingTab = 2, watchlistTab = 3;

  /// Set to a sub tab to switch to it (e.g. when a notification opens Plans).
  static final openTab = ValueNotifier<int?>(null);

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  AppLocalizations get _t => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    PlansScreen.openTab.addListener(_openRequestedTab);
    _openRequestedTab();
  }

  void _openRequestedTab() {
    final tab = PlansScreen.openTab.value;
    if (tab == null || tab < 0 || tab >= _tabController.length) return;
    _tabController.animateTo(tab);
    PlansScreen.openTab.value = null;
  }

  @override
  void dispose() {
    PlansScreen.openTab.removeListener(_openRequestedTab);
    _tabController.dispose();
    super.dispose();
  }

  void _showAddModal() {
    final currentTab = _tabController.index;
    if (currentTab == 0) {
      _showAddEventDialog();
    } else if (currentTab == 1) {
      _showAddTaskDialog();
    } else if (currentTab == 2) {
      _showAddShoppingDialog();
    } else {
      WatchlistTab.showEditor(context);
    }
  }

  void _showAddEventDialog() {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
    TimeOfDay? selectedTime;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return AlertDialog(
            title: Text(_t.text('add_event')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    textCapitalization: TextCapitalization.sentences,
                    controller: titleController,
                    inputFormatters: TextLimits.max(TextLimits.title),
                    decoration: InputDecoration(labelText: _t.text('event_title_label')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    textCapitalization: TextCapitalization.sentences,
                    controller: descController,
                    inputFormatters: TextLimits.max(TextLimits.longText),
                    decoration: InputDecoration(labelText: _t.text('event_desc_label')),
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    tileColor: isDark ? AppColors.darkSurface : AppColors.background,
                    leading: const Icon(Icons.calendar_today_rounded, color: AppColors.primary),
                    title: Text(DateFormat('d MMMM yyyy', _lang).format(selectedDate)),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateUtils.dateOnly(DateTime.now()),
                        lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                      );
                      if (picked != null) {
                        setModalState(() => selectedDate = picked);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    tileColor: isDark ? AppColors.darkSurface : AppColors.background,
                    leading: const Icon(Icons.schedule_rounded, color: AppColors.primary),
                    title: Text(selectedTime == null ? _t.text('event_add_time') : selectedTime!.format(context)),
                    trailing: selectedTime == null
                        ? null
                        : IconButton(
                            tooltip: _t.text('event_remove_time'),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setModalState(() => selectedTime = null),
                          ),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: selectedTime ?? const TimeOfDay(hour: 19, minute: 0),
                      );
                      if (picked != null) setModalState(() => selectedTime = picked);
                    },
                  ),
                ],
              ),
            ),
            actions: dialogActions([
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t.text('cancel'))),
              ElevatedButton(
                style: AppTheme.dialogButtonStyle(),
                onPressed: () {
                  if (titleController.text.trim().isNotEmpty) {
                    final day = DateUtils.dateOnly(selectedDate);
                    Provider.of<PlansProvider>(context, listen: false).addEvent(
                      titleController.text.trim(),
                      selectedTime == null
                          ? day
                          : day.add(Duration(hours: selectedTime!.hour, minutes: selectedTime!.minute)),
                      description: descController.text.trim().isNotEmpty ? descController.text.trim() : null,
                    );
                    Navigator.pop(ctx);
                  }
                },
                child: Text(_t.text('save')),
              ),
            ]),
          );
        },
      ),
    );
  }

  void _showAddTaskDialog() {
    final titleController = TextEditingController();
    String assignedTo = 'both';
    DateTime? dueDate;
    // A task can't go to a partner who hasn't joined yet.
    final isPaired = Provider.of<AppStateProvider>(context, listen: false).currentUser.isPaired;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            scrollable: true,
            title: Text(_t.text('add_task')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  textCapitalization: TextCapitalization.sentences,
                  controller: titleController,
                  inputFormatters: TextLimits.max(TextLimits.title),
                  decoration: InputDecoration(labelText: _t.text('task_title_label')),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: assignedTo,
                  decoration: InputDecoration(labelText: _t.text('task_assign_label')),
                  items: [
                    DropdownMenuItem(value: 'both', child: Text(_t.text('task_assign_both'))),
                    DropdownMenuItem(value: 'me', child: Text(_t.text('task_assign_me'))),
                    if (isPaired) DropdownMenuItem(value: 'partner', child: Text(_t.text('task_assign_partner'))),
                  ],
                  onChanged: (val) {
                    if (val != null) setModalState(() => assignedTo = val);
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_rounded, color: AppColors.primary),
                  title: Text(
                    dueDate == null
                        ? _t.text('task_add_due')
                        : _t.textf('task_due', {'date': DateFormat('d MMMM', _lang).format(dueDate!)}),
                  ),
                  trailing: dueDate == null
                      ? null
                      : IconButton(
                          tooltip: _t.text('event_remove_time'),
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setModalState(() => dueDate = null),
                        ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: dueDate ?? DateTime.now(),
                      firstDate: DateUtils.dateOnly(DateTime.now()),
                      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                    );
                    if (picked != null) setModalState(() => dueDate = picked);
                  },
                ),
              ],
            ),
            actions: dialogActions([
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t.text('cancel'))),
              ElevatedButton(
                style: AppTheme.dialogButtonStyle(),
                onPressed: () {
                  if (titleController.text.trim().isNotEmpty) {
                    Provider.of<PlansProvider>(
                      context,
                      listen: false,
                    ).addTask(titleController.text.trim(), assignedTo: assignedTo, dueDate: dueDate);
                    Navigator.pop(ctx);
                  }
                },
                child: Text(_t.text('add')),
              ),
            ]),
          );
        },
      ),
    );
  }

  void _showAddShoppingDialog() {
    final nameController = TextEditingController();
    String category = 'market';
    int quantity = 1;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            scrollable: true,
            title: Text(_t.text('add_shopping_item')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  textCapitalization: TextCapitalization.sentences,
                  controller: nameController,
                  inputFormatters: TextLimits.max(TextLimits.title),
                  decoration: InputDecoration(labelText: _t.text('shopping_name_label')),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: InputDecoration(labelText: _t.text('shopping_category_label')),
                  items: [
                    DropdownMenuItem(value: 'market', child: Text(_t.text('shopping_cat_market'))),
                    DropdownMenuItem(value: 'home', child: Text(_t.text('shopping_cat_home'))),
                    DropdownMenuItem(value: 'other', child: Text(_t.text('shopping_cat_other'))),
                  ],
                  onChanged: (val) {
                    if (val != null) setModalState(() => category = val);
                  },
                ),
                const SizedBox(height: 12),
                _QuantityStepper(value: quantity, onChanged: (n) => setModalState(() => quantity = n)),
              ],
            ),
            actions: dialogActions([
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t.text('cancel'))),
              ElevatedButton(
                style: AppTheme.dialogButtonStyle(),
                onPressed: () {
                  if (nameController.text.trim().isNotEmpty) {
                    final appState = Provider.of<AppStateProvider>(context, listen: false);
                    Provider.of<PlansProvider>(context, listen: false).addShoppingItem(
                      nameController.text.trim(),
                      category: category,
                      quantity: quantity,
                      addedBy: appState.currentUser.name,
                    );
                    Navigator.pop(ctx);
                  }
                },
                child: Text(_t.text('add')),
              ),
            ]),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 15.5;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.text('plans_title')),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          // Four tabs: less side padding so the labels fit on a phone; with
          // large text they would be cut, so the bar scrolls instead.
          isScrollable: largeText,
          tabAlignment: largeText ? TabAlignment.start : null,
          labelPadding: EdgeInsets.symmetric(horizontal: largeText ? 14 : 4),
          tabs: [
            Tab(icon: const Icon(Icons.calendar_month_rounded, size: 20), text: l10n.text('tab_calendar')),
            Tab(icon: const Icon(Icons.checklist_rounded, size: 20), text: l10n.text('tab_tasks')),
            Tab(icon: const Icon(Icons.shopping_bag_outlined, size: 20), text: l10n.text('tab_shopping')),
            Tab(icon: const Icon(Icons.movie_filter_outlined, size: 20), text: l10n.text('tab_watchlist')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCalendarTab(theme, isDark),
          _buildTasksTab(theme, isDark),
          _buildShoppingTab(theme, isDark),
          const WatchlistTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        // Tabs live in one IndexedStack: each FAB needs its own hero tag.
        heroTag: 'plans_fab',
        onPressed: _showAddModal,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: Text(_t.text('add_new'), style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, IconData icon, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: AppColors.textSecondaryOf(context)),
            const SizedBox(height: 12),
            Text(message, style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  /// The reunion set on the home screen, while it is today or later.
  DateTime? _upcomingReunion(DateTime? date) {
    if (date == null) return null;
    final now = DateTime.now();
    return date.isBefore(DateTime(now.year, now.month, now.day)) ? null : date;
  }

  Widget _buildCalendarTab(ThemeData theme, bool isDark) {
    final plansProvider = Provider.of<PlansProvider>(context);
    final events = plansProvider.events;
    final user = Provider.of<AppStateProvider>(context).currentUser;
    final reunion = _upcomingReunion(user.nextReunionDate);

    if (events.isEmpty && reunion == null) {
      return _buildEmptyState(theme, Icons.event_note_rounded, _t.text('events_empty'));
    }

    final today = DateUtils.dateOnly(DateTime.now());
    final sorted = [...events]..sort((a, b) => a.date.compareTo(b.date));
    final upcoming = sorted.where((e) => !e.date.isBefore(today)).toList();
    final past = sorted.where((e) => e.date.isBefore(today)).toList().reversed.toList();

    Widget eventCard(CalendarEvent event) {
      final hasTime = event.date.hour != 0 || event.date.minute != 0;
      return _buildDateCard(
        theme,
        isDark,
        date: event.date,
        title: event.title,
        description: event.description,
        dateText: hasTime
            ? '${DateFormat('d MMMM yyyy, EEEE', _lang).format(event.date)} · ${DateFormat.Hm(_lang).format(event.date)}'
            : DateFormat('d MMMM yyyy, EEEE', _lang).format(event.date),
        trailing: IconButton(
          tooltip: _t.text('delete'),
          icon: Icon(Icons.delete_outline_rounded, color: AppColors.textSecondaryOf(context), size: 20),
          onPressed: () {
            final removed = plansProvider.deleteEvent(event.id);
            if (removed != null) showUndoSnackBar(context, () => plansProvider.restoreEvent(removed));
          },
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        if (reunion != null)
          _buildDateCard(
            theme,
            isDark,
            date: reunion,
            label: _t.text('next_reunion'),
            title: user.reunionLocation != null && user.reunionLocation!.isNotEmpty
                ? user.reunionLocation!
                : _t.text('reunion_default_place'),
            dateText:
                '${DateFormat('d MMMM yyyy, EEEE', _lang).format(reunion)} · '
                '${DateFormat.Hm(_lang).format(reunion)}',
          ),
        ...upcoming.map(eventCard),
        if (past.isNotEmpty)
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(
                _t.textf('events_past', {'n': past.length}),
                style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.textSecondaryOf(context)),
              ),
              children: past.map(eventCard).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildDateCard(
    ThemeData theme,
    bool isDark, {
    required DateTime date,
    required String title,
    required String dateText,
    String? label,
    String? description,
    Widget? trailing,
  }) {
    final labelColor = isDark ? AppColors.primaryLight : AppColors.primaryDark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  Text(
                    '${date.day}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                  Text(
                    DateFormat('MMM', _lang).format(date),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primaryDark),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (label != null) ...[
                    Row(
                      children: [
                        Icon(Icons.flight_rounded, size: 14, color: labelColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: labelColor),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  if (description != null) ...[
                    const SizedBox(height: 4),
                    Text(description, style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13)),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    dateText,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildTasksTab(ThemeData theme, bool isDark) {
    final plansProvider = Provider.of<PlansProvider>(context);
    final tasks = plansProvider.tasks;

    if (tasks.isEmpty) {
      return _buildEmptyState(theme, Icons.checklist_rounded, _t.text('tasks_empty'));
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      itemCount: tasks.length,
      itemBuilder: (context, index) {
        final task = tasks[index];

        return Card(
          child: ListTile(
            leading: IconButton(
              icon: Icon(
                task.isCompleted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: task.isCompleted ? AppColors.primary : AppColors.textSecondaryOf(context),
                size: 24,
              ),
              onPressed: () => plansProvider.toggleTask(task.id),
            ),
            title: Text(
              task.title,
              style: TextStyle(
                decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                color: task.isCompleted ? AppColors.textSecondaryOf(context) : null,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              [
                _t.text(switch (plansProvider.assigneeOf(task)) {
                  'me' => 'task_assigned_me',
                  'partner' => 'task_assigned_partner',
                  _ => 'task_assigned_both',
                }),
                if (task.dueDate != null)
                  _t.textf('task_due', {'date': DateFormat('d MMMM', _lang).format(task.dueDate!)}),
              ].join(' · '),
              style: TextStyle(
                fontSize: 12,
                color:
                    !task.isCompleted &&
                        task.dueDate != null &&
                        task.dueDate!.isBefore(DateUtils.dateOnly(DateTime.now()))
                    ? Colors.redAccent
                    : null,
              ),
            ),
            trailing: IconButton(
              icon: Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.textSecondaryOf(context)),
              onPressed: () {
                final removed = plansProvider.deleteTask(task.id);
                if (removed != null) showUndoSnackBar(context, () => plansProvider.restoreTask(removed));
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildShoppingTab(ThemeData theme, bool isDark) {
    final plansProvider = Provider.of<PlansProvider>(context);
    final items = plansProvider.shoppingList;

    if (items.isEmpty) {
      return _buildEmptyState(theme, Icons.shopping_bag_outlined, _t.text('shopping_empty'));
    }

    final bought = plansProvider.boughtCount;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      itemCount: items.length + (bought > 0 ? 1 : 0),
      itemBuilder: (context, index) {
        if (bought > 0) {
          if (index == 0) {
            return Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const Key('clear_bought'),
                onPressed: () {
                  final removed = plansProvider.clearBought();
                  if (removed.isEmpty) return;
                  showUndoSnackBar(
                    context,
                    () => plansProvider.restoreShoppingItems(removed),
                    message: _t.textf('shopping_cleared', {'n': removed.length}),
                  );
                },
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: Text(_t.textf('shopping_clear_bought', {'n': bought})),
              ),
            );
          }
          index--;
        }
        final item = items[index];

        return Card(
          child: ListTile(
            onLongPress: () => _editShoppingQuantity(item),
            leading: IconButton(
              tooltip: _t.textf(item.isBought ? 'a11y_mark_not_bought' : 'a11y_mark_bought', {'title': item.name}),
              icon: Icon(
                item.isBought ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                color: item.isBought ? AppColors.accentTeal : AppColors.textSecondaryOf(context),
                size: 24,
              ),
              onPressed: () => plansProvider.toggleShoppingItem(item.id),
            ),
            title: Text(
              item.quantity > 1 ? _t.textf('shopping_qty_name', {'name': item.name, 'n': item.quantity}) : item.name,
              style: TextStyle(
                decoration: item.isBought ? TextDecoration.lineThrough : null,
                color: item.isBought ? AppColors.textSecondaryOf(context) : null,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              _t.textf('shopping_added_by', {
                'name': item.addedBy,
                'category': _t.text(switch (item.category) {
                  'market' => 'shopping_cat_market',
                  'home' => 'shopping_cat_home',
                  _ => 'shopping_cat_other',
                }),
              }),
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: _t.text('shopping_qty_edit'),
                  icon: Icon(Icons.exposure_rounded, size: 20, color: AppColors.textSecondaryOf(context)),
                  onPressed: () => _editShoppingQuantity(item),
                ),
                IconButton(
                  tooltip: _t.text('delete'),
                  icon: Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.textSecondaryOf(context)),
                  onPressed: () {
                    final removed = plansProvider.deleteShoppingItem(item.id);
                    if (removed != null) showUndoSnackBar(context, () => plansProvider.restoreShoppingItem(removed));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _editShoppingQuantity(ShoppingItem item) async {
    var quantity = item.quantity;
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(item.name),
          content: _QuantityStepper(value: quantity, onChanged: (n) => setModalState(() => quantity = n)),
          actions: dialogActions([
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t.text('cancel'))),
            ElevatedButton(
              style: AppTheme.dialogButtonStyle(),
              onPressed: () => Navigator.pop(ctx, quantity),
              child: Text(_t.text('save')),
            ),
          ]),
        ),
      ),
    );
    if (result != null && mounted) {
      Provider.of<PlansProvider>(context, listen: false).setShoppingQuantity(item.id, result);
    }
  }
}

/// "Adet: − 2 +"
class _QuantityStepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _QuantityStepper({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(l10n.text('shopping_qty_label'), style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        IconButton(
          key: const Key('qty_minus'),
          tooltip: l10n.text('shopping_qty_less'),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        Semantics(
          liveRegion: true,
          child: Text('$value', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        IconButton(
          key: const Key('qty_plus'),
          tooltip: l10n.text('shopping_qty_more'),
          onPressed: value < PlansProvider.maxQuantity ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ],
    );
  }
}
