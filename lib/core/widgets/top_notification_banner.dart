import 'dart:async';

import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// A notification that slides in from the top while the app is open, like
/// the system banner. Tapping it calls [onTap]; it hides after a few seconds
/// or when swiped up.
class TopNotificationBanner {
  TopNotificationBanner._();

  static OverlayEntry? _current;

  static const displayDuration = Duration(seconds: 4);

  static void show(
    BuildContext context, {
    String? title,
    String? body,
    VoidCallback? onTap,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    hide();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _BannerView(
        title: title,
        body: body,
        onTap: onTap,
        onDismissed: () {
          if (_current == entry) _current = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  static void hide() {
    final entry = _current;
    _current = null;
    if (entry != null && entry.mounted) entry.remove();
  }
}

class _BannerView extends StatefulWidget {
  final String? title;
  final String? body;
  final VoidCallback? onTap;
  final VoidCallback onDismissed;

  const _BannerView({this.title, this.body, this.onTap, required this.onDismissed});

  @override
  State<_BannerView> createState() => _BannerViewState();
}

class _BannerViewState extends State<_BannerView> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
  );
  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(TopNotificationBanner.displayDuration, _close);
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    if (mounted) await _controller.reverse();
    widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final curved = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final title = widget.title?.trim() ?? '';
    final body = widget.body?.trim() ?? '';

    final card = Material(
      color: isDark ? AppColors.darkCardBg : AppColors.surface,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('top_notification_banner'),
        onTap: () {
          _close();
          widget.onTap?.call();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
                child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title.isNotEmpty)
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                        ),
                      ),
                    if (body.isNotEmpty)
                      Text(
                        body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: AppColors.textSecondaryOf(context)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: Dismissible(
              key: const ValueKey('top_notification_dismiss'),
              direction: DismissDirection.up,
              onDismissed: (_) {
                _closing = true;
                _timer?.cancel();
                widget.onDismissed();
              },
              child: reduceMotion
                  ? FadeTransition(opacity: curved, child: card)
                  : SlideTransition(
                      position: Tween(begin: const Offset(0, -1.4), end: Offset.zero).animate(curved),
                      child: FadeTransition(opacity: curved, child: card),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
