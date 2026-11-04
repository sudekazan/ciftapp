import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/memory_item.dart';

/// A fixed-size (story aspect ratio), shareable card for one memory: photo,
/// title, date and a small brand watermark. Captured to a PNG by the caller
/// (via `RepaintBoundary`) and sent through the system share sheet.
class MemoryShareCard extends StatelessWidget {
  static const double width = 360;
  static const double height = 640;

  final MemoryItem memory;

  const MemoryShareCard({super.key, required this.memory});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final photo = memory.primaryImageUrl;

    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(0),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo != null)
              Image(
                image: photo.startsWith('http') ? NetworkImage(photo) as ImageProvider : FileImage(File(photo)),
                fit: BoxFit.cover,
              )
            else
              const DecoratedBox(decoration: BoxDecoration(gradient: AppColors.primaryGradient)),

            // Bottom gradient so the text stays readable over any photo.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.transparent, Colors.black87],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),

            // Brand watermark.
            Positioned(
              top: 20,
              left: 20,
              child: Row(
                children: [
                  const Icon(Icons.favorite_rounded, color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    l10n.text('app_name'),
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      shadows: const [Shadow(color: Colors.black45, blurRadius: 6)],
                    ),
                  ),
                ],
              ),
            ),

            // Title, date and note snippet.
            Positioned(
              left: 20,
              right: 20,
              bottom: 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    memory.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    DateFormat('d MMMM yyyy', Localizations.localeOf(context).languageCode).format(memory.date),
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  if (memory.note.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      memory.note.trim(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white.withValues(alpha: 0.95),
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
