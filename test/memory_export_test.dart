import 'package:ciftapp/core/localization/app_localizations.dart';
import 'package:ciftapp/core/models/memory_item.dart';
import 'package:ciftapp/core/services/memory_export_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the collage uses every photo, in rows of at most three', () {
    for (var n = 1; n <= 20; n++) {
      final rows = MemoryExportService.collageRows(n);
      expect(rows.fold<int>(0, (a, b) => a + b), n, reason: '$n photos');
      expect(rows.every((r) => r >= 1 && r <= 3), isTrue, reason: '$n photos');
    }
    expect(MemoryExportService.collageRows(0), isEmpty);
    expect(MemoryExportService.collageRows(2), [2]);
    expect(MemoryExportService.collageRows(3), [1, 2]);
    expect(MemoryExportService.collageRows(4), [1, 3]);
    expect(MemoryExportService.collageRows(8), [2, 3, 3]);
    expect(MemoryExportService.collageRows(9), [3, 3, 3]);
  });

  test('a cancelled export stops before building the album', () async {
    final token = MemoryExportCancelToken()..cancel();
    await expectLater(
      MemoryExportService.exportPdf(
        memories: [MemoryItem(id: 'm1', title: 'Deniz', note: '', date: DateTime(2026, 6, 1))],
        l10n: AppLocalizations(const Locale('tr')),
        lang: 'tr',
        title: 'Anılarımız',
        cancelToken: token,
      ),
      throwsA(isA<MemoryExportCancelled>()),
    );
  });
}
