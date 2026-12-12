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

/// Stops a running [MemoryExportService.exportPdf] at its next step.
class MemoryExportCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Thrown by [MemoryExportService.exportPdf] once its token is cancelled.
class MemoryExportCancelled implements Exception {
  const MemoryExportCancelled();
}

/// Builds a PDF album of the couple's memories (each memory starts a page and
/// shows all its photos as a collage), e.g. to keep a copy before leaving a
/// couple.
class MemoryExportService {
  MemoryExportService._();

  static const _pink = PdfColor.fromInt(0xFFE85A8A);
  static const _gap = 6.0;
  static const _parallelDownloads = 4;

  /// Photos per collage row: three or four photos open with a large one,
  /// larger sets are rows of three, led by a row of one or two when the count
  /// does not divide by three. 7 → [1, 3, 3], 8 → [2, 3, 3].
  @visibleForTesting
  static List<int> collageRows(int count) {
    if (count <= 0) return const [];
    if (count <= 2) return [count];
    if (count == 3) return const [1, 2];
    final lead = count % 3;
    return [if (lead > 0) lead, for (var i = 0; i < count ~/ 3; i++) 3];
  }

  static double _rowHeight(int photosInRow, {required bool onlyRow}) => switch (photosInRow) {
        1 => onlyRow ? 420 : 300,
        2 => onlyRow ? 300 : 210,
        _ => 150,
      };

  /// One widget per row, so a long collage continues on the next page.
  static List<pw.Widget> _collage(List<pw.MemoryImage> photos) {
    final rows = collageRows(photos.length);
    final widgets = <pw.Widget>[];
    var next = 0;
    for (final size in rows) {
      final height = _rowHeight(size, onlyRow: rows.length == 1);
      final rowPhotos = photos.sublist(next, next + size);
      next += size;
      widgets.add(pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: _gap),
        child: pw.Row(
          children: [
            for (var i = 0; i < rowPhotos.length; i++)
              pw.Expanded(
                child: pw.Padding(
                  padding: pw.EdgeInsets.only(left: i == 0 ? 0 : _gap / 2, right: i == rowPhotos.length - 1 ? 0 : _gap / 2),
                  child: pw.ClipRRect(
                    horizontalRadius: 8,
                    verticalRadius: 8,
                    child: pw.SizedBox(height: height, child: pw.Image(rowPhotos[i], fit: pw.BoxFit.cover)),
                  ),
                ),
              ),
          ],
        ),
      ));
    }
    return widgets;
  }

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

  /// Writes the album to a temporary file and returns it. [onProgress] gets
  /// the photos read so far and the total; a cancelled [cancelToken] throws
  /// [MemoryExportCancelled] at the next photo batch.
  static Future<File> exportPdf({
    required List<MemoryItem> memories,
    required AppLocalizations l10n,
    required String lang,
    required String title,
    MemoryExportCancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  }) async {
    void checkCancelled() {
      if (cancelToken?.isCancelled ?? false) throw const MemoryExportCancelled();
    }

    checkCancelled();
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans.ttf'));
    final theme = pw.ThemeData.withFont(base: font, bold: font);
    final doc = pw.Document(title: title, author: 'Yanyana', theme: theme);
    final dateFormat = DateFormat('d MMMM yyyy', lang);
    final sorted = [...memories]..sort((a, b) => a.date.compareTo(b.date));
    final totalPhotos = sorted.fold<int>(0, (sum, m) => sum + m.imageUrls.length);
    var donePhotos = 0;
    onProgress?.call(0, totalPhotos);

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
      final urls = memory.imageUrls;
      for (var i = 0; i < urls.length; i += _parallelDownloads) {
        checkCancelled();
        final batch = urls.skip(i).take(_parallelDownloads).toList();
        final results = await Future.wait(batch.map(_photoBytes));
        for (final bytes in results) {
          if (bytes == null) continue;
          try {
            photos.add(pw.MemoryImage(bytes));
          } catch (e) {
            debugPrint('MemoryExportService: unreadable photo skipped: $e');
          }
        }
        donePhotos += batch.length;
        onProgress?.call(donePhotos, totalPhotos);
      }
      checkCancelled();
      final meta = [
        dateFormat.format(memory.date),
        if (memory.location != null && memory.location!.isNotEmpty) memory.location!,
      ].join(' · ');

      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        build: (_) => [
          pw.Text(memory.title, style: pw.TextStyle(fontSize: 22, color: _pink)),
          pw.SizedBox(height: 4),
          pw.Text(meta, style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
          pw.SizedBox(height: 14),
          ..._collage(photos),
          if (photos.isNotEmpty) pw.SizedBox(height: 6),
          if (memory.note.isNotEmpty) pw.Text(memory.note, style: const pw.TextStyle(fontSize: 12, lineSpacing: 3)),
          if (memory.tags.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text(memory.tags.map((t) => '#$t').join('  '),
                style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey600)),
          ],
        ],
      ));
    }

    checkCancelled();
    final bytes = await doc.save();
    checkCancelled();
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final file = File('${dir.path}/yanyana_anilar_$stamp.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
