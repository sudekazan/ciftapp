import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/content_labels.dart';
import '../../../core/models/memory_item.dart';
import '../../../core/providers/memories_provider.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/providers/reactions_provider.dart';
import '../../../core/widgets/reaction_bar.dart';
import '../widgets/memory_share_card.dart';
import '../widgets/memory_photo.dart';
import '../widgets/memory_photo_viewer.dart';
import 'add_memory_screen.dart';
import '../../../core/widgets/dialog_actions.dart';

class MemoryDetailScreen extends StatefulWidget {
  final MemoryItem memory;

  const MemoryDetailScreen({super.key, required this.memory});

  @override
  State<MemoryDetailScreen> createState() => _MemoryDetailScreenState();
}

class _MemoryDetailScreenState extends State<MemoryDetailScreen> {
  late PageController _pageController;
  int _currentPhotoIndex = 0;

  AppLocalizations get _t => AppLocalizations.of(context);

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  Future<void> _openPhotoViewer(List<String> photos, int index) async {
    final last = await openMemoryPhotoViewer(context, photos, initialIndex: index);
    if (!mounted || last == null || last == _currentPhotoIndex) return;
    if (_pageController.hasClients) _pageController.jumpToPage(last);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _openShareSheet() async {
    final l10n = _t;
    final shareKey = GlobalKey();
    bool isSharing = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? AppColors.darkSurface : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.text('memory_share_preview_title'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: RepaintBoundary(
                    key: shareKey,
                    child: MemoryShareCard(memory: widget.memory),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: isSharing
                      ? null
                      : () async {
                          setSheetState(() => isSharing = true);
                          final ok = await _captureAndShare(shareKey);
                          if (!ctx.mounted) return;
                          setSheetState(() => isSharing = false);
                          if (ok) Navigator.pop(ctx);
                        },
                  icon: isSharing
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.ios_share_rounded),
                  label: Text(isSharing ? l10n.text('memory_share_preparing') : l10n.text('memory_share_button')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Renders the on-screen [MemoryShareCard] to a PNG and opens the system
  /// share sheet. Returns whether it succeeded (the sheet is only dismissed
  /// on success, so the user can retry otherwise).
  Future<bool> _captureAndShare(GlobalKey key) async {
    // iPad shows the share sheet as a popover and needs an anchor.
    final box = context.findRenderObject() as RenderBox?;
    try {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return false;

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/yanyana_memory_${widget.memory.id}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);

      final result = await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        sharePositionOrigin: box == null || !box.hasSize
            ? null
            : Rect.fromCenter(center: box.localToGlobal(box.size.center(Offset.zero)), width: 1, height: 1),
      ));
      if (result.status != ShareResultStatus.dismissed) {
        unawaited(AnalyticsService.log('memory_shared'));
      }
      return true;
    } catch (e) {
      debugPrint('MemoryDetailScreen: share card error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t.text('memory_share_failed'))));
      }
      return false;
    }
  }

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t.text('memory_delete_title')),
        content: Text(_t.text('memory_delete_confirm')),
        actions: dialogActions([
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t.text('cancel'))),
          ElevatedButton(
            style: AppTheme.dialogButtonStyle(backgroundColor: Colors.redAccent),
            onPressed: () {
              Provider.of<MemoriesProvider>(context, listen: false).deleteMemory(widget.memory.id);
              Navigator.pop(ctx); // Close dialog
              Navigator.pop(context); // Close detail screen
            },
            child: Text(_t.text('delete')),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // Live copy: edits and favourites made on either phone show up here.
    final memory = Provider.of<MemoriesProvider>(context).memories
            .where((m) => m.id == widget.memory.id)
            .firstOrNull ??
        widget.memory;
    final photos = memory.imageUrls;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // Collapsible Carousel App Bar
          SliverAppBar(
            expandedHeight: 340,
            pinned: true,
            actions: [
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Colors.black45,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.ios_share_rounded, color: Colors.white, size: 20),
                ),
                tooltip: _t.text('memory_share_tooltip'),
                onPressed: _openShareSheet,
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Colors.black45,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.edit_rounded, color: Colors.white, size: 20),
                ),
                tooltip: _t.text('edit_memory'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => AddMemoryScreen(editing: memory)),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Colors.black45,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 20),
                ),
                tooltip: _t.text('memory_delete_title'),
                onPressed: _confirmDelete,
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: photos.isNotEmpty
                  ? Stack(
                      children: [
                        PageView.builder(
                          controller: _pageController,
                          itemCount: photos.length,
                          onPageChanged: (i) => setState(() => _currentPhotoIndex = i),
                          itemBuilder: (context, index) {
                            final url = photos[index];
                            return Semantics(
                              button: true,
                              label: _t.text('photo_view_full'),
                              child: GestureDetector(
                                onTap: () => _openPhotoViewer(photos, index),
                                child: MemoryPhoto(url, showPendingBadge: true),
                              ),
                            );
                          },
                        ),
                        // Dark gradient overlay on bottom
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 80,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.6),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                        // Photo dots & counter
                        if (photos.length > 1)
                          Positioned(
                            bottom: 16,
                            left: 0,
                            right: 0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.photo_library_rounded, color: Colors.white, size: 14),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${_currentPhotoIndex + 1} / ${photos.length}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    )
                  : Container(
                      color: AppColors.primarySoft,
                      child: const Center(
                        child: Icon(Icons.photo_rounded, size: 64, color: AppColors.primary),
                      ),
                    ),
            ),
          ),

          // Detail Content
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Mood & Location Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (memory.mood != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            ContentLabels.mood(_t, memory.mood!),
                            style: const TextStyle(
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      if (memory.location != null)
                        Row(
                          children: [
                            const Icon(Icons.location_on_rounded, color: AppColors.primary, size: 16),
                            const SizedBox(width: 4),
                            Text(
                              memory.location!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Title
                  Text(
                    memory.title,
                    style: theme.textTheme.displayLarge?.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Date
                  Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, size: 16, color: AppColors.textSecondaryOf(context)),
                      const SizedBox(width: 6),
                      Text(
                        DateFormat('d MMMM yyyy, EEEE', Localizations.localeOf(context).languageCode).format(memory.date),
                        style: TextStyle(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Note Box
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCardBg : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? AppColors.darkDivider : AppColors.divider,
                      ),
                      boxShadow: [
                        if (!isDark)
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.format_quote_rounded, color: AppColors.primary, size: 24),
                            SizedBox(width: 6),
                            Text(
                              _t.text('memory_story_label'),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          memory.note,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            height: 1.6,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ReactionBar(target: ReactionTarget.memory, id: memory.id),
                  const SizedBox(height: 24),

                  // Gallery Thumbnails List (Tüm Fotoğraflar)
                  if (photos.length > 1) ...[
                    Text(
                      _t.textf('memory_all_photos', {'n': photos.length}),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 85,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: photos.length,
                        itemBuilder: (context, index) {
                          final isSelected = _currentPhotoIndex == index;
                          final url = photos[index];

                          return GestureDetector(
                            onTap: () {
                              _pageController.animateToPage(
                                index,
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 85,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected ? AppColors.primary : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: MemoryPhoto(url),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Tags
                  if (memory.tags.isNotEmpty) ...[
                    Text(
                      _t.text('memory_tags_label'),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: memory.tags.map((tag) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkSurface : AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark ? AppColors.darkDivider : AppColors.divider,
                          ),
                        ),
                        child: Text(
                          '#$tag',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                        ),
                      )).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
