import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';

/// A memory photo from the cloud or from this device.
///
/// A device path that does not exist here (a photo the partner has not
/// uploaded yet) shows a "waiting for upload" placeholder instead of a broken
/// image; a local photo that is not uploaded yet gets a small badge.
class MemoryPhoto extends StatelessWidget {
  const MemoryPhoto(this.url, {super.key, this.fit = BoxFit.cover, this.showPendingBadge = false});

  final String url;
  final BoxFit fit;

  /// Shows a "not uploaded yet" badge on photos that only exist on this device.
  final bool showPendingBadge;

  static bool isPending(String url) => !url.startsWith('http');

  Widget _placeholder(BuildContext context, {required bool waiting}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: isDark ? AppColors.darkSurface : AppColors.primarySoft,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(waiting ? Icons.cloud_upload_outlined : Icons.broken_image_outlined, color: AppColors.primary),
          if (waiting) ...[
            const SizedBox(height: 4),
            Text(
              AppLocalizations.of(context).text('photo_waiting_upload'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: AppColors.primaryDark),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (url.startsWith('http')) {
      return Image.network(
        url,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (ctx, _, _) => _placeholder(ctx, waiting: false),
      );
    }
    final file = File(url);
    if (!file.existsSync()) return _placeholder(context, waiting: true);
    final image = Image.file(file, fit: fit, width: double.infinity, height: double.infinity);
    if (!showPendingBadge) return image;
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        Positioned(
          left: 8,
          bottom: 8,
          child: Tooltip(
            message: AppLocalizations.of(context).text('photo_not_uploaded'),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), shape: BoxShape.circle),
              child: const Icon(Icons.cloud_off_rounded, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
