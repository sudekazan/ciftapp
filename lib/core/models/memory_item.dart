class MemoryItem {
  final String id;
  final String title;
  final String note;
  final DateTime date;
  final List<String> imageUrls;
  final String? location;
  final String? mood; // Romantik, Eğlenceli, Kutlama, Macera, Huzur
  final List<String> tags;
  final bool isFavorite;

  MemoryItem({
    required this.id,
    required this.title,
    required this.note,
    required this.date,
    List<String>? imageUrls,
    String? imageUrl,
    this.location,
    this.mood,
    this.tags = const [],
    this.isFavorite = false,
  }) : imageUrls = imageUrls ?? (imageUrl != null ? [imageUrl] : []);

  String? get primaryImageUrl => imageUrls.isNotEmpty ? imageUrls.first : null;
  String? get imageUrl => primaryImageUrl;

  MemoryItem copyWith({
    String? id,
    String? title,
    String? note,
    DateTime? date,
    List<String>? imageUrls,
    String? location,
    String? mood,
    List<String>? tags,
    bool? isFavorite,
  }) {
    return MemoryItem(
      id: id ?? this.id,
      title: title ?? this.title,
      note: note ?? this.note,
      date: date ?? this.date,
      imageUrls: imageUrls ?? this.imageUrls,
      location: location ?? this.location,
      mood: mood ?? this.mood,
      tags: tags ?? this.tags,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }
}

/// How often a special day comes back. Stored as its name.
enum CountdownRepeat {
  none,
  weekly,
  monthly,
  yearly;

  static CountdownRepeat? tryParse(Object? name) => values.where((r) => r.name == name).firstOrNull;
}

class CountdownEvent {
  final String id;
  final String titleTr;
  final String titleEn;
  final DateTime targetDate;
  final String icon; // heart, plane, ring, home, cake
  final CountdownRepeat repeat;

  CountdownEvent({
    required this.id,
    required this.titleTr,
    required this.titleEn,
    required this.targetDate,
    this.icon = 'heart',
    this.repeat = CountdownRepeat.none,
  });

  /// Birthdays and anniversaries: comes back every year.
  bool get isAnniversary => repeat == CountdownRepeat.yearly;
  bool get repeats => repeat != CountdownRepeat.none;

  CountdownEvent copyWith({String? titleTr, String? titleEn, DateTime? targetDate, CountdownRepeat? repeat}) =>
      CountdownEvent(
        id: id,
        titleTr: titleTr ?? this.titleTr,
        titleEn: titleEn ?? this.titleEn,
        targetDate: targetDate ?? this.targetDate,
        icon: icon,
        repeat: repeat ?? this.repeat,
      );

  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  /// [day] of [month] in [year], or the month's last day when it is shorter
  /// (31 January → 28 February).
  static DateTime _monthDay(int year, int month, int day) {
    final last = DateTime.utc(year, month + 1, 0).day;
    return DateTime.utc(year, month, day > last ? last : day);
  }

  /// The day this event is celebrated next. Weekly and monthly days start on
  /// their date; yearly days repeat every year.
  DateTime nextOccurrence([DateTime? now]) {
    final today = _day(now ?? DateTime.now());
    final first = _day(targetDate);
    switch (repeat) {
      case CountdownRepeat.none:
        return first;
      case CountdownRepeat.yearly:
        var next = _monthDay(today.year, targetDate.month, targetDate.day);
        if (next.isBefore(today)) next = _monthDay(today.year + 1, targetDate.month, targetDate.day);
        return next;
      case CountdownRepeat.monthly:
        if (!first.isBefore(today)) return first;
        var next = _monthDay(today.year, today.month, targetDate.day);
        if (next.isBefore(today)) next = _monthDay(today.year, today.month + 1, targetDate.day);
        return next;
      case CountdownRepeat.weekly:
        if (!first.isBefore(today)) return first;
        final late = today.difference(first).inDays % 7;
        return late == 0 ? today : today.add(Duration(days: 7 - late));
    }
  }

  /// Calendar days until the event (0 = today, negative = passed). Counted in
  /// whole days, so the day itself never shows "0 days passed".
  int daysUntil([DateTime? now]) =>
      nextOccurrence(now).difference(_day(now ?? DateTime.now())).inDays;

  bool isToday([DateTime? now]) => daysUntil(now) == 0;
  bool isPastAt([DateTime? now]) => daysUntil(now) < 0;

  String getTitle(String lang) => lang == 'en' ? titleEn : titleTr;
}
