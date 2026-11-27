import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/notification_prefs.dart';
import '../../../core/providers/app_state_provider.dart';

/// Ana sayfada doğum günü geri sayımı: partnerin doğum gününe 7 gün ve daha
/// az kaldığında (sunucu hatırlatmasıyla aynı aralık) ya da bugün kullanıcının
/// kendi doğum günüyse görünür.
class BirthdayBanner extends StatelessWidget {
  static const showWithinDays = 7;

  final VoidCallback? onTap;
  final DateTime? today;

  const BirthdayBanner({super.key, this.onTap, this.today});

  /// Gösterilecek metnin anahtarı ve gün sayısı; gösterilmeyecekse null.
  static (String, int)? messageFor({DateTime? mine, DateTime? partner, required DateTime today}) {
    if (partner != null) {
      final n = Birthday.daysUntil(partner, today);
      if (n == 0) return ('birthday_home_partner_today', 0);
      if (n == 1) return ('birthday_home_partner_tomorrow', 1);
      if (n <= showWithinDays) return ('birthday_home_partner', n);
    }
    if (mine != null && Birthday.daysUntil(mine, today) == 0) return ('birthday_home_mine_today', 0);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppStateProvider>(context);
    final message = messageFor(
      mine: appState.myBirthday,
      partner: appState.partnerBirthday,
      today: today ?? DateTime.now(),
    );
    if (message == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final (key, n) = message;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
            child: const Icon(Icons.cake_rounded, color: AppColors.primary),
          ),
          title: Text(
            l10n.textf(key, {'n': n}),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }
}
