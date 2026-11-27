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

class CountdownEvent {
  final String id;
  final String titleTr;
  final String titleEn;
  final DateTime targetDate;
  final String icon; // heart, plane, ring, home, cake
  final bool isAnniversary;

  CountdownEvent({
    required this.id,
    required this.titleTr,
    required this.titleEn,
    required this.targetDate,
    this.icon = 'heart',
    this.isAnniversary = false,
  });

  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  /// The day this event is celebrated next: yearly days repeat every year.
  DateTime nextOccurrence([DateTime? now]) {
    final today = _day(now ?? DateTime.now());
    if (!isAnniversary) return _day(targetDate);
    var next = DateTime.utc(today.year, targetDate.month, targetDate.day);
    if (next.isBefore(today)) next = DateTime.utc(today.year + 1, targetDate.month, targetDate.day);
    return next;
  }

  /// Calendar days until the event (0 = today, negative = passed). Counted in
  /// whole days, so the day itself never shows "0 days passed".
  int daysUntil([DateTime? now]) =>
      nextOccurrence(now).difference(_day(now ?? DateTime.now())).inDays;

  bool isToday([DateTime? now]) => daysUntil(now) == 0;
  bool isPastAt([DateTime? now]) => daysUntil(now) < 0;

  String getTitle(String lang) => lang == 'en' ? titleEn : titleTr;
}
