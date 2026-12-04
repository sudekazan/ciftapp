import '../localization/app_localizations.dart';

enum RelationshipMode {
  longDistance,
  coLiving,
}

extension RelationshipModeExtension on RelationshipMode {
  String get id => this == RelationshipMode.longDistance ? 'long_distance' : 'co_living';

  /// Short name of the mode (translations: `mode_name_ld` / `mode_name_cl`).
  String title(AppLocalizations l10n) =>
      l10n.text(this == RelationshipMode.longDistance ? 'mode_name_ld' : 'mode_name_cl');
}
