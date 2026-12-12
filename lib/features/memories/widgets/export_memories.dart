import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/providers/memories_provider.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/memory_export_service.dart';

/// Builds the PDF album of all memories and opens the share sheet
/// (save to Files, send, print...). The progress dialog can cancel it.
Future<void> exportMemoriesPdf(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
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

  final cancelToken = MemoryExportCancelToken();
  final progress = ValueNotifier<(int, int)>((0, 0));
  var dialogOpen = true;
  void closeDialog() {
    if (!dialogOpen) return;
    dialogOpen = false;
    navigator.pop();
  }

  void cancel() {
    cancelToken.cancel();
    closeDialog();
  }

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      // Back button cancels instead of leaving the work running unseen.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) cancel();
      },
      child: AlertDialog(
        content: ValueListenableBuilder<(int, int)>(
          valueListenable: progress,
          builder: (_, value, _) {
            final (done, total) = value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.text('export_pdf_preparing')),
                const SizedBox(height: 16),
                LinearProgressIndicator(value: total == 0 ? null : done / total),
                if (total > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.textf('export_pdf_progress', {'done': done, 'total': total}),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ],
            );
          },
        ),
        actions: [
          TextButton(onPressed: cancel, child: Text(l10n.text('cancel'))),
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
      cancelToken: cancelToken,
      onProgress: (done, total) => progress.value = (done, total),
    );
    if (cancelToken.isCancelled) return;
    closeDialog();
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin));
    await AnalyticsService.log('memories_exported', {'count': memories.length});
  } on MemoryExportCancelled {
    // The dialog is already closed.
  } catch (e) {
    closeDialog();
    messenger.showSnackBar(SnackBar(content: Text(l10n.text('export_pdf_failed'))));
  } finally {
    progress.dispose();
  }
}
