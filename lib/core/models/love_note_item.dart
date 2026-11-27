class LoveNoteItem {
  final String id;
  final String senderName;
  final String title;
  final String content;
  final int colorHex; // Pastel post-it colors (e.g. 0xFFFFE5EC, 0xFFFFF3CD, 0xFFE2F0CB, 0xFFE0E7FF)
  final DateTime createdAt;
  final DateTime? unlockDate; // If set, acts as a Time Capsule locked until this date
  final bool isOpened;

  /// The capsule's text is still sealed on the server (`couples/{id}/sealed`,
  /// readable only by its author); [content] is empty until the server opens it.
  final bool isSealed;

  LoveNoteItem({
    required this.id,
    required this.senderName,
    required this.title,
    required this.content,
    required this.colorHex,
    required this.createdAt,
    this.unlockDate,
    this.isOpened = false,
    this.isSealed = false,
  });

  bool get isTimeCapsule => unlockDate != null;

  bool get isLocked {
    if (unlockDate == null) return false;
    return DateTime.now().isBefore(unlockDate!) && !isOpened;
  }

  /// The unlock time has passed but the server has not delivered the text yet.
  bool get isOpening => isSealed && !isLocked;

  /// Whether [content] may be shown.
  bool get canShowContent => !isLocked && !isSealed;

  Duration get remainingTime {
    if (unlockDate == null) return Duration.zero;
    final diff = unlockDate!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  LoveNoteItem copyWith({
    String? id,
    String? senderName,
    String? title,
    String? content,
    int? colorHex,
    DateTime? createdAt,
    DateTime? unlockDate,
    bool? isOpened,
    bool? isSealed,
  }) {
    return LoveNoteItem(
      id: id ?? this.id,
      senderName: senderName ?? this.senderName,
      title: title ?? this.title,
      content: content ?? this.content,
      colorHex: colorHex ?? this.colorHex,
      createdAt: createdAt ?? this.createdAt,
      unlockDate: unlockDate ?? this.unlockDate,
      isOpened: isOpened ?? this.isOpened,
      isSealed: isSealed ?? this.isSealed,
    );
  }
}
