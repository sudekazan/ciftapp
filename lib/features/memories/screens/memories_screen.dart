import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/content_labels.dart';
import '../../../core/models/memory_item.dart';
import '../../../core/models/notification_prefs.dart';
import '../../../core/widgets/empty_state_card.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/memories_provider.dart';
import '../../../core/premium/limits.dart';
import '../../../core/premium/premium_gate.dart';
import 'add_memory_screen.dart';
import 'memory_detail_screen.dart';
import '../widgets/memory_photo.dart';
import '../widgets/export_memories.dart';
import '../../../core/constants/text_limits.dart';
import '../../../core/widgets/dialog_actions.dart';
import '../../../core/widgets/form_dialog.dart';

class MemoriesScreen extends StatefulWidget {
  const MemoriesScreen({super.key});

  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  bool _onlyFavorites = false;

  AppLocalizations get _t => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)..addListener(_onTabChanged);
  }

  // The FAB label and action follow the selected tab.
  int _fabTab = 0;
  void _onTabChanged() {
    if (_tabController.index != _fabTab) setState(() => _fabTab = _tabController.index);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddMemory() => openAddMemory(context);

  void _deleteCountdown(String id) {
    final provider = Provider.of<MemoriesProvider>(context, listen: false);
    final removed = provider.deleteCountdown(id);
    if (removed == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(_t.text('item_deleted')),
      duration: const Duration(seconds: 6),
      persist: false,
      action: SnackBarAction(label: _t.text('undo'), onPressed: () => provider.restoreCountdown(removed)),
    ));
  }

  /// Adds a special day, or edits [existing] (title, date and how often it repeats).
  void _showAddCountdown({CountdownEvent? existing}) {
    final titleTrController = TextEditingController(text: existing?.getTitle(_lang));
    DateTime targetDate = existing?.targetDate ?? DateTime.now().add(const Duration(days: 30));
    var repeat = existing?.repeat ?? CountdownRepeat.none;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return FormDialog(
            icon: Icons.celebration_rounded,
            title: _t.text(existing == null ? 'add_countdown' : 'edit_countdown'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  textCapitalization: TextCapitalization.sentences,
                  controller: titleTrController,
                  inputFormatters: TextLimits.max(TextLimits.title),
                  decoration: InputDecoration(labelText: _t.text('countdown_title_label')),
                ),
                const SizedBox(height: 14),
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  tileColor: isDark ? AppColors.darkSurface : AppColors.background,
                  leading: const Icon(Icons.cake_rounded, color: AppColors.primary),
                  title: Text(DateFormat('d MMMM yyyy', _lang).format(targetDate)),
                  onTap: () async {
                    final today = DateUtils.dateOnly(DateTime.now());
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: targetDate,
                      firstDate: DateTime(1950),
                      lastDate: today.add(const Duration(days: 365 * 3)),
                    );
                    if (picked != null) {
                      setModalState(() {
                        targetDate = picked;
                        // A past day (birthday, anniversary) only makes sense when it repeats.
                        if (picked.isBefore(today) && repeat == CountdownRepeat.none) repeat = CountdownRepeat.yearly;
                      });
                    }
                  },
                ),
                const SizedBox(height: 14),
                Text(_t.text('countdown_repeat_label'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CountdownRepeat.values.map((option) {
                    final isSelected = repeat == option;
                    return ChoiceChip(
                      label: Text(_t.text('countdown_repeat_${option.name}')),
                      selected: isSelected,
                      selectedColor: AppColors.primarySoft,
                      labelStyle: TextStyle(
                        color: isSelected ? AppColors.primaryDark : null,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 12,
                      ),
                      onSelected: (val) {
                        if (val) setModalState(() => repeat = option);
                      },
                    );
                  }).toList(),
                ),
                if (repeat == CountdownRepeat.weekly || repeat == CountdownRepeat.monthly) ...[
                  const SizedBox(height: 8),
                  Text(
                    _t.text('countdown_repeat_hint'),
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                  ),
                ],
              ],
            ),
            actions: dialogActions([
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t.text('cancel'))),
              ElevatedButton(
                style: AppTheme.dialogButtonStyle(),
                onPressed: () {
                  final title = titleTrController.text.trim();
                  if (title.isEmpty) return;
                  final provider = Provider.of<MemoriesProvider>(context, listen: false);
                  if (existing == null) {
                    provider.addCountdown(titleTr: title, titleEn: title, targetDate: targetDate, repeat: repeat);
                  } else {
                    // The title is entered in one language and saved in both, as when adding.
                    final changedTitle = title != existing.getTitle(_lang);
                    provider.updateCountdown(existing.copyWith(
                      titleTr: changedTitle ? title : null,
                      titleEn: changedTitle ? title : null,
                      targetDate: targetDate,
                      repeat: repeat,
                    ));
                  }
                  Navigator.pop(ctx);
                },
                child: Text(_t.text(existing == null ? 'add' : 'save')),
              ),
            ]),
          );
        },
      ),
    );
  }

  String _countdownSubtitle(CountdownEvent item) {
    final format = DateFormat('d MMMM yyyy', _lang);
    final suffix = switch (item.repeat) {
      CountdownRepeat.none => null,
      CountdownRepeat.weekly => 'countdown_weekly',
      CountdownRepeat.monthly => 'countdown_monthly',
      CountdownRepeat.yearly => 'countdown_yearly',
    };
    return suffix == null ? format.format(item.targetDate) : '${format.format(item.nextOccurrence())} · ${_t.text(suffix)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.text('memories_title')),
        actions: [
          IconButton(
            tooltip: l10n.text('export_pdf_tile'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => exportMemoriesPdf(context),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          tabs: [
            Tab(icon: const Icon(Icons.photo_library_rounded, size: 20), text: l10n.text('tab_memory_book')),
            Tab(icon: const Icon(Icons.timer_outlined, size: 20), text: l10n.text('tab_countdowns')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMemoryBookTab(theme, isDark, l10n),
          _buildCountdownsTab(theme, isDark, l10n),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        // Tabs live in one IndexedStack: each FAB needs its own hero tag.
        heroTag: 'memories_fab',
        onPressed: () {
          if (_fabTab == 0) {
            _showAddMemory();
          } else {
            _showAddCountdown();
          }
        },
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: Text(_t.text(_fabTab == 0 ? 'add_memory_short' : 'add_countdown_short'), style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildMemoryBookTab(ThemeData theme, bool isDark, AppLocalizations l10n) {
    final memoriesProvider = Provider.of<MemoriesProvider>(context);
    final allMemories = memoriesProvider.memories;
    final isPremium = Provider.of<AppStateProvider>(context).currentUser.isPremium;
    final l10n = AppLocalizations.of(context);

    final filteredMemories = allMemories.where((memory) {
      if (_onlyFavorites && !memory.isFavorite) return false;
      final query = _searchController.text.trim().toLowerCase();
      if (query.isNotEmpty) {
        final inTitle = memory.title.toLowerCase().contains(query);
        final inNote = memory.note.toLowerCase().contains(query);
        final inLocation = memory.location?.toLowerCase().contains(query) ?? false;
        final inTags = memory.tags.any((t) => t.toLowerCase().contains(query));
        return inTitle || inNote || inLocation || inTags;
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        // Free plan usage (premium: unlimited)
        if (!isPremium) ...[
          InkWell(
            onTap: () => PremiumGate.openPaywall(context, PaywallSource.memoryLimit),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: AppColors.darkCardGradient,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.accentGold.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.photo_library_rounded, color: AppColors.accentGold, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.textf('memories_free_usage', {'n': allMemories.length, 'm': Limits.freeMemories}),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (allMemories.length / Limits.freeMemories).clamp(0.0, 1.0),
                            minHeight: 5,
                            backgroundColor: Colors.white.withValues(alpha: 0.2),
                            color: AppColors.accentGold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.textf('memories_upgrade_hint', {'m': Limits.premiumPhotosPerMemory}),
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Search and Favorites Filter Bar
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: _t.text('memories_search_hint'),
                  prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.primary),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              avatar: Icon(
                _onlyFavorites ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: 16,
                color: _onlyFavorites ? Colors.redAccent : AppColors.primary,
              ),
              label: Text(_t.text(_onlyFavorites ? 'favorites' : 'cat_all')),
              selected: _onlyFavorites,
              onSelected: (val) => setState(() => _onlyFavorites = val),
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (filteredMemories.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 40),
            alignment: Alignment.center,
            child: Column(
              children: [
                Icon(Icons.search_off_rounded, size: 48, color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary),
                const SizedBox(height: 12),
                Text(
                  _t.text(_onlyFavorites ? 'memories_no_favorites' : 'memories_no_results'),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          )
        else
          ...filteredMemories.map((memory) {
            final dateStr = DateFormat('d MMMM yyyy', _lang).format(memory.date);
            final firstImage = memory.primaryImageUrl;
            final totalPhotos = memory.imageUrls.length;

            return Card(
              // Keyed by memory: when a card leaves the list (e.g. unfavorited
              // under the favorites filter) its pressed state must not pass to
              // the card that takes its place.
              key: ValueKey(memory.id),
              margin: const EdgeInsets.only(bottom: 16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => MemoryDetailScreen(memory: memory)),
                  );
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (firstImage != null)
                      Stack(
                        children: [
                          SizedBox(
                            height: 190,
                            width: double.infinity,
                            child: MemoryPhoto(firstImage, showPendingBadge: true),
                          ),
                          // Favorite Toggle Icon
                          Positioned(
                            top: 10,
                            right: 10,
                            // Its own ink response: a plain GestureDetector here
                            // let the card under it light up as if pressed.
                            child: Material(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => memoriesProvider.toggleFavorite(memory.id),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Icon(
                                    memory.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                    color: memory.isFavorite ? Colors.redAccent : Colors.white,
                                    size: 20,
                                    semanticLabel: _t.text('favorites'),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Photo Count Badge
                          if (totalPhotos > 1)
                            Positioned(
                              bottom: 10,
                              right: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.photo_library_rounded, color: Colors.white, size: 14),
                                    const SizedBox(width: 4),
                                    Text(
                                      _t.textf('photo_count', {'n': totalPhotos}),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          // Mood Badge
                          if (memory.mood != null)
                            Positioned(
                              top: 10,
                              left: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  ContentLabels.mood(_t, memory.mood!),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.calendar_today_rounded, size: 13, color: AppColors.primary),
                                const SizedBox(width: 6),
                                Text(dateStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
                              ],
                            ),
                            if (memory.location != null)
                              Row(
                                children: [
                                  Icon(Icons.location_on_rounded, size: 13, color: AppColors.textSecondaryOf(context)),
                                  const SizedBox(width: 4),
                                  Text(memory.location!, style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context))),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          memory.title,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          memory.note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Wrap(
                              spacing: 6,
                              children: memory.tags.map((tag) => Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isDark ? AppColors.darkSurface : AppColors.background,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text('#$tag', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                              )).toList(),
                            ),
                            Row(
                              children: [
                                Text(_t.text('view'), style: TextStyle(color: AppColors.primaryTextOf(context), fontSize: 12, fontWeight: FontWeight.bold)),
                                SizedBox(width: 2),
                                Icon(Icons.chevron_right_rounded, color: AppColors.primary, size: 18),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  /// The next anniversary of the day the couple got together, from the date
  /// entered at setup (not shown on the start day itself).
  Widget? _buildAnniversaryCard(ThemeData theme, DateTime start) {
    final next = Birthday.nextOccurrence(start, DateTime.now());
    final years = next.year - start.year;
    if (years < 1) return null;
    return _buildBirthdayCard(
      theme,
      _t.text('special_anniversary_title'),
      start,
      icon: Icons.favorite_rounded,
      detail: years == 1 ? _t.text('calendar_anniversary_one') : _t.textf('calendar_anniversary_years', {'n': years}),
    );
  }

  Widget _buildBirthdayCard(ThemeData theme, String title, DateTime birthday,
      {IconData icon = Icons.cake_rounded, String? detail}) {
    final now = DateTime.now();
    final days = Birthday.daysUntil(birthday, now);
    final next = Birthday.nextOccurrence(birthday, now);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(16)),
              child: Center(child: Icon(icon, color: AppColors.primary, size: 26)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 4),
                  Text(
                    '${DateFormat('d MMMM yyyy', _lang).format(next)} · ${detail ?? _t.text('countdown_yearly')}',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
              child: Text(
                days == 0 ? _t.text('countdown_today') : _t.textf('days_left', {'n': days}),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCountdownsTab(ThemeData theme, bool isDark, AppLocalizations l10n) {
    final memoriesProvider = Provider.of<MemoriesProvider>(context);
    final appState = Provider.of<AppStateProvider>(context);
    final countdowns = memoriesProvider.countdowns;
    final daysTogether = appState.currentUser.daysTogether;
    final anniversaryCard = _buildAnniversaryCard(theme, appState.currentUser.relationshipStartDate);
    final hasAutomaticDays =
        anniversaryCard != null || appState.partnerBirthday != null || appState.myBirthday != null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        // Days Together Hero
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: AppColors.heartGradient,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.3),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              const Icon(Icons.favorite_rounded, color: Colors.white, size: 36),
              const SizedBox(height: 10),
              Text(
                _t.textf('days_together_count', {'n': daysTogether}),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _t.text('days_together_sub'),
                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Yıl dönümü başlangıç tarihinden, doğum günleri profilden gelir
        // (her yıl tekrarlanır, sunucu hatırlatır).
        ?anniversaryCard,
        if (appState.partnerBirthday case final birthday?)
          _buildBirthdayCard(theme, _t.text('birthday_partner_title'), birthday),
        if (appState.myBirthday case final birthday?)
          _buildBirthdayCard(theme, _t.text('birthday_mine_title'), birthday),

        // "No special days yet" only when the list is truly empty: the
        // anniversary and birthdays above already count as special days.
        if (countdowns.isEmpty && !hasAutomaticDays)
          EmptyStateCard(
            icon: Icons.celebration_rounded,
            title: _t.text('countdowns_empty_title'),
            message: _t.text('countdowns_empty_body'),
            actionLabel: _t.text('countdowns_empty_btn'),
            onAction: _showAddCountdown,
          ),

        ...([...countdowns]..sort((a, b) {
                // Upcoming first (soonest on top), passed days at the end.
                final da = a.daysUntil(), db = b.daysUntil();
                if ((da < 0) != (db < 0)) return da < 0 ? 1 : -1;
                return da < 0 ? db.compareTo(da) : da.compareTo(db);
              }))
            .map((item) {
          final daysUntil = item.daysUntil();
          final isPast = daysUntil < 0;
          final isToday = daysUntil == 0;
          final days = daysUntil.abs();

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: item.repeats ? AppColors.primarySoft : AppColors.secondarySoft.withValues(alpha: isDark ? 0.2 : 0.8),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Center(
                      child: Icon(
                        item.icon == 'plane'
                            ? Icons.flight_takeoff_rounded
                            : (item.icon == 'cake' ? Icons.cake_rounded : Icons.favorite_rounded),
                        color: item.repeats ? AppColors.primary : AppColors.secondary,
                        size: 26,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.getTitle(appState.currentLanguage),
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _countdownSubtitle(item),
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isPast
                          ? (isDark ? AppColors.darkSurface : AppColors.divider)
                          : AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isToday ? _t.text('countdown_today') : _t.textf(isPast ? 'days_passed' : 'days_left', {'n': days}),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isPast ? AppColors.textSecondaryOf(context) : AppColors.primary,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: _t.text('more_options'),
                    icon: Icon(Icons.more_vert_rounded, color: AppColors.textSecondaryOf(context)),
                    onSelected: (value) =>
                        value == 'edit' ? _showAddCountdown(existing: item) : _deleteCountdown(item.id),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'edit', child: Text(_t.text('edit_btn'))),
                      PopupMenuItem(value: 'delete', child: Text(_t.text('delete'))),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
