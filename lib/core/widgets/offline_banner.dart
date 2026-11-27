import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../localization/app_localizations.dart';
import '../services/connection_status.dart';

/// "You're offline, changes will sync later." Shown above the bottom bar.
class OfflineBanner extends StatelessWidget {
  final ConnectionStatus? status;

  const OfflineBanner({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    final s = status ?? ConnectionStatus.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: s.offline,
      builder: (context, offline, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: !offline
              ? const SizedBox(width: double.infinity)
              : Semantics(
                  liveRegion: true,
                  container: true,
                  child: Container(
                    key: const Key('offline_banner'),
                    width: double.infinity,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkSurface
                        : AppColors.textPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.cloud_off_rounded, color: Colors.white, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppLocalizations.of(context).text('offline_banner'),
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}
