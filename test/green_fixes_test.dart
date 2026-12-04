import 'dart:math' as math;

import 'package:ciftapp/core/constants/app_colors.dart';
import 'package:ciftapp/core/localization/app_localizations.dart';
import 'package:ciftapp/core/models/relationship_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('locked badge text on the gold-tinted chip reaches 4.5:1 in both themes', () {
    final gold = AppColors.accentGold.withValues(alpha: 0.12);
    final lightChip = Color.alphaBlend(gold, Colors.white);
    final darkChip = Color.alphaBlend(gold, AppColors.darkCardBg);
    expect(_contrast(AppColors.accentGoldText, lightChip), greaterThanOrEqualTo(4.5));
    expect(_contrast(AppColors.accentGold, darkChip), greaterThanOrEqualTo(4.5));
  });

  test('relationship mode names come from the translations', () {
    final tr = AppLocalizations(const Locale('tr'));
    final en = AppLocalizations(const Locale('en'));
    expect(RelationshipMode.longDistance.title(tr), 'Uzak Mesafe');
    expect(RelationshipMode.coLiving.title(tr), 'Birlikte Yaşıyoruz');
    expect(RelationshipMode.longDistance.title(en), 'Long Distance');
    expect(RelationshipMode.coLiving.title(en), 'Living Together');
    expect(en.text('lifetime_no_renew_info'), isNot('lifetime_no_renew_info'));
    expect(tr.text('lifetime_no_renew_info'), isNot('lifetime_no_renew_info'));
  });
}
