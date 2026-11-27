import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/memories_provider.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/memory_export_service.dart';

/// Builds the PDF album of all memories and opens the share sheet
/// (save to Files, send, print...).
Future<void> exportMemoriesPdf(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final memories = Provider.of<MemoriesProvider>(context, listen: false).memories;
  final appState = Provider.of<AppStateProvider>(context, listen: false);
  if (memories.isEmpty) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.text('export_pdf_empty'))));
    return;
  }
  final user = appState.currentUser;
  final title = user.isPaired && user.partnerName != null ? '${user.name} & ${user.partnerName}' : l10n.text('export_pdf_title');
  // iPad shows the share sheet as a popover and needs an anchor.
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize
      ? null
      : Rect.fromCenter(center: box.localToGlobal(box.size.center(Offset.zero)), width: 1, height: 1);

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: Row(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(child: Text(l10n.text('export_pdf_preparing'))),
        ],
      ),
    ),
  );
  try {
    final file = await MemoryExportService.exportPdf(
      memories: memories,
      l10n: l10n,
      lang: appState.currentLanguage,
      title: title,
    );
    navigator.pop();
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin));
    await AnalyticsService.log('memories_exported', {'count': memories.length});
  } catch (e) {
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(l10n.text('export_pdf_failed'))));
  }
}
