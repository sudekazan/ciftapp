import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../localization/app_localizations.dart';
import '../models/memory_item.dart';
import 'photo_storage.dart';

/// Builds a PDF album of the couple's memories (one memory per page with up
/// to two photos), e.g. to keep a copy before leaving a couple.
class MemoryExportService {
  MemoryExportService._();

  static const _maxPhotosPerPage = 2;
  static const _pink = PdfColor.fromInt(0xFFE85A8A);

  static Future<Uint8List?> _photoBytes(String url) async {
    try {
      if (url.startsWith('http')) {
        final client = HttpClient();
        try {
          final response = await (await client.getUrl(Uri.parse(url))).close();
          if (response.statusCode != 200) return null;
          return await consolidateHttpClientResponseBytes(response);
        } finally {
          client.close();
        }
      }
      final file = File(PhotoStorage.resolveSync(url));
      return await file.exists() ? await file.readAsBytes() : null;
    } catch (e) {
      debugPrint('MemoryExportService: photo skipped: $e');
      return null;
    }
  }

  /// Writes the album to a temporary file and returns it.
  static Future<File> exportPdf({
    required List<MemoryItem> memories,
    required AppLocalizations l10n,
    required String lang,
    required String title,
  }) async {
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans.ttf'));
    final theme = pw.ThemeData.withFont(base: font, bold: font);
    final doc = pw.Document(title: title, author: 'Yanyana', theme: theme);
    final dateFormat = DateFormat('d MMMM yyyy', lang);
    final sorted = [...memories]..sort((a, b) => a.date.compareTo(b.date));

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (_) => pw.Center(
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Text(title, style: pw.TextStyle(fontSize: 30, color: _pink)),
            pw.SizedBox(height: 12),
            pw.Text(l10n.textf('export_pdf_count', {'n': sorted.length}), style: const pw.TextStyle(fontSize: 14)),
            if (sorted.isNotEmpty) ...[
              pw.SizedBox(height: 6),
              pw.Text(
                '${dateFormat.format(sorted.first.date)} – ${dateFormat.format(sorted.last.date)}',
                style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700),
              ),
            ],
          ],
        ),
      ),
    ));

    for (final memory in sorted) {
      final photos = <pw.MemoryImage>[];
      for (final url in memory.imageUrls.take(_maxPhotosPerPage)) {
        final bytes = await _photoBytes(url);
        if (bytes != null) photos.add(pw.MemoryImage(bytes));
      }
      final meta = [
        dateFormat.format(memory.date),
        if (memory.location != null && memory.location!.isNotEmpty) memory.location!,
      ].join(' · ');

      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(memory.title, style: pw.TextStyle(fontSize: 22, color: _pink)),
            pw.SizedBox(height: 4),
            pw.Text(meta, style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
            pw.SizedBox(height: 14),
            for (final photo in photos) ...[
              pw.ClipRRect(
                horizontalRadius: 10,
                verticalRadius: 10,
                child: pw.Image(photo, height: photos.length > 1 ? 250 : 420, fit: pw.BoxFit.cover),
              ),
              pw.SizedBox(height: 10),
            ],
            if (memory.note.isNotEmpty) pw.Text(memory.note, style: const pw.TextStyle(fontSize: 12, lineSpacing: 3)),
            if (memory.tags.isNotEmpty) ...[
              pw.SizedBox(height: 8),
              pw.Text(memory.tags.map((t) => '#$t').join('  '),
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
            ],
          ],
        ),
      ));
    }

    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final file = File('${dir.path}/yanyana_anilar_$stamp.pdf');
    await file.writeAsBytes(await doc.save(), flush: true);
    return file;
  }
}
