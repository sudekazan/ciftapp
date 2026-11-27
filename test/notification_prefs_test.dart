import 'package:ciftapp/core/models/notification_prefs.dart';
import 'package:ciftapp/features/home/widgets/birthday_banner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationPrefs', () {
    test('defaults: everything on except opt-in types, quiet hours 23-08 on', () {
      const p = NotificationPrefs();
      expect(NotificationCategory.values.where((c) => !c.optIn).every(p.isOn), isTrue);
      expect(p.isOn(NotificationCategory.completed), isFalse);
      expect(p.toJson(), {'off': <String>[], 'on': <String>[], 'quiet': true, 'quietStart': 23, 'quietEnd': 8});
      expect(p.isDefault, isTrue);
    });

    test('category names match the backend list', () {
      expect(NotificationCategory.values.map((c) => c.name).toList(),
          ['pulse', 'dailyQuestion', 'memories', 'notes', 'plans', 'reminders', 'celebrations', 'completed']);
    });

    test('opt-in types are stored in "on"', () {
      final p = const NotificationPrefs().toggled(NotificationCategory.completed, true);
      expect(p.isOn(NotificationCategory.completed), isTrue);
      expect(p.toJson()['on'], ['completed']);
      expect(p.toJson()['off'], isEmpty);
      expect(NotificationPrefs.fromJson(p.toJson()), p);
      expect(p.toggled(NotificationCategory.completed, false).isDefault, isTrue);
      // An opt-in name in "off" (or a normal one in "on") is ignored.
      expect(NotificationPrefs.fromJson({'off': ['completed'], 'on': ['pulse']}).isDefault, isTrue);
    });

    test('toggling and json round trip; unknown values are ignored', () {
      final p = const NotificationPrefs()
          .toggled(NotificationCategory.notes, false)
          .toggled(NotificationCategory.pulse, false)
          .copyWith(quiet: false, quietEnd: 7);
      expect(p.toJson()['off'], ['pulse', 'notes']);
      expect(NotificationPrefs.fromJson(p.toJson()), p);
      expect(p.toggled(NotificationCategory.pulse, true).isOn(NotificationCategory.pulse), isTrue);

      final parsed = NotificationPrefs.fromJson({'off': ['pulse', 'nope'], 'quietStart': 30, 'quiet': 'x'});
      expect(parsed.off, {NotificationCategory.pulse});
      expect(parsed.quietStart, 23);
      expect(parsed.quiet, isTrue);
    });
  });

  group('Birthday', () {
    test('key round trip', () {
      expect(Birthday.toKey(DateTime(1998, 6, 3)), '1998-06-03');
      expect(Birthday.parse('1998-06-03'), DateTime(1998, 6, 3));
      expect(Birthday.parse(null), isNull);
      expect(Birthday.parse('bozuk'), isNull);
    });

    test('days until the next birthday, across new year and Feb 29', () {
      final b = DateTime(1998, 6, 10);
      expect(Birthday.daysUntil(b, DateTime(2026, 6, 10, 18)), 0);
      expect(Birthday.daysUntil(b, DateTime(2026, 6, 3)), 7);
      expect(Birthday.daysUntil(b, DateTime(2026, 6, 11)), 364);
      expect(Birthday.daysUntil(DateTime(1990, 1, 2), DateTime(2026, 12, 31)), 2);
      expect(Birthday.nextOccurrence(DateTime(2000, 2, 29), DateTime(2027, 1, 1)), DateTime(2027, 2, 28));
      expect(Birthday.nextOccurrence(DateTime(2000, 2, 29), DateTime(2028, 1, 1)), DateTime(2028, 2, 29));
    });
  });

  test('home banner shows the partner birthday within a week and the own one on the day', () {
    final today = DateTime(2026, 6, 3);
    expect(BirthdayBanner.messageFor(partner: DateTime(1998, 6, 10), today: today), ('birthday_home_partner', 7));
    expect(BirthdayBanner.messageFor(partner: DateTime(1998, 6, 11), today: today), isNull);
    expect(BirthdayBanner.messageFor(partner: DateTime(1998, 6, 4), today: today), ('birthday_home_partner_tomorrow', 1));
    expect(BirthdayBanner.messageFor(partner: DateTime(1998, 6, 3), today: today), ('birthday_home_partner_today', 0));
    expect(BirthdayBanner.messageFor(mine: DateTime(2000, 6, 3), today: today), ('birthday_home_mine_today', 0));
    expect(BirthdayBanner.messageFor(today: today), isNull);
  });
}
