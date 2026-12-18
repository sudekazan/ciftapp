import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/dreams_provider.dart';
import '../../../core/providers/memories_provider.dart';
import '../../../core/providers/plans_provider.dart';
import '../../../core/widgets/undo_snackbar.dart';
import '../../../core/models/plan_item.dart';
import '../../../core/models/relationship_mode.dart';
import '../../../core/constants/text_limits.dart';
import '../calendar_entries.dart';
import '../widgets/month_calendar.dart';
import '../widgets/watchlist_tab.dart';
import '../../../core/widgets/dialog_actions.dart';
import '../../../core/widgets/form_dialog.dart';

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  /// Sub tabs. Tasks and shopping are for couples who live together; in
  /// long distance mode they are hidden (their data is kept).
  static const calendarTab = 0, tasksTab = 1, shoppingTab = 2, watchlistTab = 3;

  /// Sub tabs shown in [mode], in order.
  static List<int> tabsFor(RelationshipMode mode) => mode == RelationshipMode.coLiving
      ? const [calendarTab, tasksTab, shoppingTab, watchlistTab]
      : const [calendarTab, watchlistTab];

  /// Set to a sub tab to switch to it (e.g. when a notification opens Plans).
  /// A tab hidden in the current mode is ignored.
  static final openTab = ValueNotifier<int?>(null);

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> with TickerProviderStateMixin {
  TabController? _controller;
  List<int> _tabs = const [];

  TabController get _tabController => _controller!;

  /// Calendar tab: the month shown and the day tapped (null: none).
  DateTime _calendarMonth = DateUtils.dateOnly(DateTime.now());
  DateTime? _selectedDay;

  AppLocalizations get _t => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    PlansScreen.openTab.addListener(_openRequestedTab);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mode = Provider.of<AppStateProvider>(context).currentUser.mode;
    final tabs = PlansScreen.tabsFor(mode);
    if (_controller != null && listEquals(tabs, _tabs)) return;
    // Mode changed (or first build): keep the open tab when it is still shown.
    final previous = _controller == null ? null : _tabs[_controller!.index];
    _controller?.dispose();
    _tabs = tabs;
    _controller = TabController(
      length: tabs.length,
      initialIndex: previous != null && tabs.contains(previous) ? tabs.indexOf(previous) : 0,
      vsync: this,
    );
    _openRequestedTab();
  }

  void _openRequestedTab() {
    final tab = PlansScreen.openTab.value;
    if (tab == null || _controller == null) return;
    PlansScreen.openTab.value = null;
    final index = _tabs.indexOf(tab);
    if (index >= 0) _tabController.animateTo(index);
  }

  @override
  void dispose() {
    PlansScreen.openTab.removeListener(_openRequestedTab);
    _controller?.dispose();
    super.dispose();
  }

  void _showAddModal() {
    switch (_tabs[_tabController.index]) {
      case PlansScreen.calendarTab:
        _showAddEventDialog();
      case PlansScreen.tasksTab:
        _showAddTaskDialog();
      case PlansScreen.shoppingTab:
        _showAddShoppingDialog();
      default:
        WatchlistTab.showEditor(context);
    }
  }

  void _showAddEventDialog() {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    // The day tapped in the calendar, when it is not past; else tomorrow.
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime selectedDate = _selectedDay != null && !_selectedDay!.isBefore(today)
        ? _selectedDay!
        : today.add(const Duration(days: 1));
    TimeOfDay? selectedTime;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return FormDialog(
            icon: Icons.event_rounded,
            title: _t.text('add_event'),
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
          return FormDialog(
            icon: Icons.task_alt_rounded,
            title: _t.text('add_task'),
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
          return FormDialog(
            icon: Icons.shopping_basket_rounded,
            title: _t.text('add_shopping_item'),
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
          // Up to four tabs: less side padding so the labels fit on a phone;
          // with large text they would be cut, so the bar scrolls instead.
          isScrollable: largeText,
          tabAlignment: largeText ? TabAlignment.start : null,
          labelPadding: EdgeInsets.symmetric(horizontal: largeText ? 14 : 4),
          tabs: [
            for (final tab in _tabs)
              switch (tab) {
                PlansScreen.calendarTab =>
                  Tab(icon: const Icon(Icons.calendar_month_rounded, size: 20), text: l10n.text('tab_calendar')),
                PlansScreen.tasksTab =>
                  Tab(icon: const Icon(Icons.checklist_rounded, size: 20), text: l10n.text('tab_tasks')),
                PlansScreen.shoppingTab =>
                  Tab(icon: const Icon(Icons.shopping_bag_outlined, size: 20), text: l10n.text('tab_shopping')),
                _ => Tab(icon: const Icon(Icons.movie_filter_outlined, size: 20), text: l10n.text('tab_watchlist')),
              },
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          for (final tab in _tabs)
            switch (tab) {
              PlansScreen.calendarTab => _buildCalendarTab(theme, isDark),
              PlansScreen.tasksTab => _buildTasksTab(theme, isDark),
              PlansScreen.shoppingTab => _buildShoppingTab(theme, isDark),
              _ => const WatchlistTab(),
            },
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

  /// How far ahead the "upcoming" list looks.
  static const _upcomingDays = 365;

  Widget _buildCalendarTab(ThemeData theme, bool isDark) {
    final plansProvider = Provider.of<PlansProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final memories = Provider.of<MemoriesProvider>(context);
    final dreams = Provider.of<DreamsProvider>(context);
    final user = appState.currentUser;
    final reunion = _upcomingReunion(user.nextReunionDate);

    List<CalendarEntry> entriesBetween(DateTime from, DateTime to) => calendarEntries(
          from: from,
          to: to,
          events: plansProvider.events,
          reunion: reunion,
          reunionPlace: user.reunionLocation,
          relationshipStart: user.relationshipStartDate,
          myBirthday: appState.myBirthday,
          partnerBirthday: appState.partnerBirthday,
          countdowns: memories.countdowns,
          notes: dreams.loveNotes,
          // Tasks are shown only where their tab is.
          tasks: _tabs.contains(PlansScreen.tasksTab) ? plansProvider.tasks : const [],
        );

    final today = DateUtils.dateOnly(DateTime.now());
    final month = DateTime(_calendarMonth.year, _calendarMonth.month);
    final nextMonth = DateTime(month.year, month.month + 1);
    final monthEntries = entriesBetween(month, nextMonth);
    final isThisMonth = month.year == today.year && month.month == today.month;

    // Below the grid: the tapped day; else what is coming (this month) or
    // the whole month shown.
    final String heading;
    final List<CalendarEntry> listed;
    final String emptyText;
    if (_selectedDay != null) {
      heading = DateFormat('d MMMM, EEEE', _lang).format(_selectedDay!);
      listed = entriesBetween(_selectedDay!, _selectedDay!.add(const Duration(days: 1)));
      emptyText = _t.text('calendar_day_empty');
    } else if (isThisMonth) {
      heading = _t.text('calendar_upcoming');
      listed = entriesBetween(today, today.add(const Duration(days: _upcomingDays)));
      emptyText = _t.text('calendar_upcoming_empty');
    } else {
      heading = DateFormat('MMMM yyyy', _lang).format(month);
      listed = monthEntries;
      emptyText = _t.text('calendar_month_empty');
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        MonthCalendar(
          month: month,
          today: today,
          selectedDay: _selectedDay,
          markedDays: {for (final e in monthEntries) e.day},
          onMonthChanged: (m) => setState(() {
            _calendarMonth = m;
            _selectedDay = null;
          }),
          onDayTapped: (day) => setState(() {
            _selectedDay = _selectedDay != null && DateUtils.isSameDay(_selectedDay, day) ? null : day;
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Semantics(
            header: true,
            child: Text(heading, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          ),
        ),
        if (listed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(emptyText, style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 14)),
          )
        else
          ...listed.map((e) => _buildEntryCard(theme, isDark, e, plansProvider)),
      ],
    );
  }

  Widget _buildEntryCard(ThemeData theme, bool isDark, CalendarEntry entry, PlansProvider plansProvider) {
    final dateText = entry.time != null
        ? '${DateFormat('d MMMM yyyy, EEEE', _lang).format(entry.day)} · ${DateFormat.Hm(_lang).format(entry.time!)}'
        : DateFormat('d MMMM yyyy, EEEE', _lang).format(entry.day);
    final (IconData? icon, String? label, String title) = switch (entry.kind) {
      CalendarEntryKind.reunion => (
          Icons.flight_rounded,
          _t.text('next_reunion'),
          entry.title.isNotEmpty ? entry.title : _t.text('reunion_default_place'),
        ),
      CalendarEntryKind.anniversary => (
          Icons.favorite_rounded,
          _t.text('calendar_anniversary'),
          entry.years == 1
              ? _t.text('calendar_anniversary_one')
              : _t.textf('calendar_anniversary_years', {'n': entry.years!}),
        ),
      CalendarEntryKind.birthday => (
          Icons.cake_rounded,
          _t.text('calendar_birthday'),
          _t.text(entry.isMine ? 'birthday_mine_title' : 'birthday_partner_title'),
        ),
      CalendarEntryKind.countdown => (
          Icons.hourglass_bottom_rounded,
          _t.text('calendar_countdown'),
          entry.countdown!.getTitle(_lang),
        ),
      CalendarEntryKind.capsule => (
          Icons.lock_clock_rounded,
          _t.text('calendar_capsule'),
          entry.title.isNotEmpty ? entry.title : _t.text('note_capsule_title'),
        ),
      CalendarEntryKind.task => (Icons.checklist_rounded, _t.text('calendar_task_due'), entry.title),
      CalendarEntryKind.event => (null, null, entry.title),
    };
    final event = entry.event;
    return _buildDateCard(
      theme,
      isDark,
      date: entry.day,
      label: label,
      labelIcon: icon,
      title: title,
      description: entry.description,
      dateText: dateText,
      trailing: event == null
          ? null
          : IconButton(
              tooltip: _t.text('delete'),
              icon: Icon(Icons.delete_outline_rounded, color: AppColors.textSecondaryOf(context), size: 20),
              onPressed: () {
                final removed = plansProvider.deleteEvent(event.id);
                if (removed != null) showUndoSnackBar(context, () => plansProvider.restoreEvent(removed));
              },
            ),
    );
  }

  Widget _buildDateCard(
    ThemeData theme,
    bool isDark, {
    required DateTime date,
    required String title,
    required String dateText,
    String? label,
    IconData? labelIcon,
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
                        Icon(labelIcon ?? Icons.event_rounded, size: 14, color: labelColor),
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
