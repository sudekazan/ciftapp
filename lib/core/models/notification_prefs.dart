/// Bildirim türleri; sunucudaki `NOTIF_CATEGORIES` ile aynı adlar
/// (`functions/lib/helpers.js`).
enum NotificationCategory {
  pulse,
  dailyQuestion,
  memories,
  notes,
  plans,
  reminders,
  celebrations,

  /// "Görev tamamlandı / ürün alındı": varsayılanı kapalı.
  completed;

  /// Varsayılanı kapalı türler; sunucudaki `OPT_IN_CATEGORIES` ile aynı.
  bool get optIn => this == completed;

  static NotificationCategory? fromName(Object? name) {
    for (final c in values) {
      if (c.name == name) return c;
    }
    return null;
  }
}

/// Kullanıcının bildirim tercihleri: kapattığı türler ve gece sessiz saatleri.
/// `couples/{id}.notifPrefs.{uid}` alanında durur; sunucu push göndermeden
/// önce bunlara bakar. Varsayılan: hepsi açık (isteğe bağlı türler kapalı),
/// sessiz saat 23:00–08:00 açık.
class NotificationPrefs {
  final Set<NotificationCategory> off;

  /// Açılan isteğe bağlı ([NotificationCategory.optIn]) türler.
  final Set<NotificationCategory> on;
  final bool quiet;
  final int quietStart;
  final int quietEnd;

  const NotificationPrefs({
    this.off = const {},
    this.on = const {},
    this.quiet = true,
    this.quietStart = 23,
    this.quietEnd = 8,
  });

  bool isOn(NotificationCategory c) => c.optIn ? on.contains(c) : !off.contains(c);

  bool get isDefault => this == const NotificationPrefs();

  NotificationPrefs toggled(NotificationCategory c, bool enabled) => c.optIn
      ? copyWith(on: enabled ? {...on, c} : ({...on}..remove(c)))
      : copyWith(off: enabled ? ({...off}..remove(c)) : {...off, c});

  NotificationPrefs copyWith({
    Set<NotificationCategory>? off,
    Set<NotificationCategory>? on,
    bool? quiet,
    int? quietStart,
    int? quietEnd,
  }) =>
      NotificationPrefs(
        off: off ?? this.off,
        on: on ?? this.on,
        quiet: quiet ?? this.quiet,
        quietStart: quietStart ?? this.quietStart,
        quietEnd: quietEnd ?? this.quietEnd,
      );

  Map<String, dynamic> toJson() => {
        // Sabit sıra: aynı tercihler her zaman aynı belgeyi üretir.
        'off': [
          for (final c in NotificationCategory.values)
            if (off.contains(c) && !c.optIn) c.name,
        ],
        'on': [
          for (final c in NotificationCategory.values)
            if (on.contains(c) && c.optIn) c.name,
        ],
        'quiet': quiet,
        'quietStart': quietStart,
        'quietEnd': quietEnd,
      };

  static int _hour(Object? v, int fallback) {
    final n = v is num ? v.toInt() : null;
    return n != null && n >= 0 && n <= 23 ? n : fallback;
  }

  factory NotificationPrefs.fromJson(Map<String, dynamic> j) {
    const d = NotificationPrefs();
    Set<NotificationCategory> read(Object? raw, bool optIn) => {
          if (raw is List)
            for (final name in raw)
              if (NotificationCategory.fromName(name) case final c? when c.optIn == optIn) c,
        };
    return NotificationPrefs(
      off: read(j['off'], false),
      on: read(j['on'], true),
      quiet: j['quiet'] is bool ? j['quiet'] as bool : d.quiet,
      quietStart: _hour(j['quietStart'], d.quietStart),
      quietEnd: _hour(j['quietEnd'], d.quietEnd),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NotificationPrefs &&
      other.quiet == quiet &&
      other.quietStart == quietStart &&
      other.quietEnd == quietEnd &&
      other.off.length == off.length &&
      other.off.containsAll(off) &&
      other.on.length == on.length &&
      other.on.containsAll(on);

  @override
  int get hashCode =>
      Object.hash(quiet, quietStart, quietEnd, Object.hashAllUnordered(off), Object.hashAllUnordered(on));
}

/// Doğum günü yardımcıları. Doğum günü `YYYY-MM-DD` olarak saklanır.
class Birthday {
  Birthday._();

  static String toKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime? parse(Object? v) {
    if (v is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(v);
    if (m == null) return null;
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  static bool _isLeap(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

  /// [birthday]'in [today]'den sonraki (ya da bugünkü) karşılığı.
  /// 29 Şubat, artık yıl olmayan yıllarda 28 Şubat sayılır (sunucu ile aynı).
  static DateTime nextOccurrence(DateTime birthday, DateTime today) {
    final start = DateTime(today.year, today.month, today.day);
    DateTime inYear(int y) =>
        birthday.month == 2 && birthday.day == 29 && !_isLeap(y) ? DateTime(y, 2, 28) : DateTime(y, birthday.month, birthday.day);
    final thisYear = inYear(today.year);
    return thisYear.isBefore(start) ? inYear(today.year + 1) : thisYear;
  }

  /// Bir sonraki doğum gününe kalan gün (bugünse 0).
  static int daysUntil(DateTime birthday, DateTime today) {
    final start = DateTime.utc(today.year, today.month, today.day);
    final next = nextOccurrence(birthday, today);
    return DateTime.utc(next.year, next.month, next.day).difference(start).inDays;
  }
}
