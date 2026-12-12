import '../models/bucket_list_item.dart';
import '../models/daily_question.dart';
import '../models/love_note_item.dart';
import '../models/memory_item.dart';
import '../models/plan_item.dart';

/// JSON (de)serialization for persisted models.
/// Kept separate from the models so their definitions stay untouched.

DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v as String);

extension MemoryItemJson on MemoryItem {
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'note': note,
        'date': date.toIso8601String(),
        'imageUrls': imageUrls,
        'location': location,
        'mood': mood,
        'tags': tags,
        'isFavorite': isFavorite,
      };

  static MemoryItem fromJson(Map<String, dynamic> j) => MemoryItem(
        id: j['id'] as String,
        title: j['title'] as String,
        note: (j['note'] as String?) ?? '',
        date: DateTime.parse(j['date'] as String),
        imageUrls: List<String>.from(j['imageUrls'] as List? ?? const []),
        location: j['location'] as String?,
        mood: j['mood'] as String?,
        tags: List<String>.from(j['tags'] as List? ?? const []),
        isFavorite: (j['isFavorite'] as bool?) ?? false,
      );
}

extension CountdownEventJson on CountdownEvent {
  Map<String, dynamic> toJson() => {
        'id': id,
        'titleTr': titleTr,
        'titleEn': titleEn,
        'targetDate': targetDate.toIso8601String(),
        'icon': icon,
        'repeat': repeat.name,
        // Read by older app versions, which only know yearly days.
        'isAnniversary': isAnniversary,
      };

  static CountdownEvent fromJson(Map<String, dynamic> j) => CountdownEvent(
        id: j['id'] as String,
        titleTr: j['titleTr'] as String,
        titleEn: j['titleEn'] as String,
        targetDate: DateTime.parse(j['targetDate'] as String),
        icon: (j['icon'] as String?) ?? 'heart',
        repeat: CountdownRepeat.tryParse(j['repeat']) ??
            ((j['isAnniversary'] as bool?) ?? false ? CountdownRepeat.yearly : CountdownRepeat.none),
      );
}

extension BucketListItemJson on BucketListItem {
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'isCompleted': isCompleted,
        'completedDate': completedDate?.toIso8601String(),
        'note': note,
        'targetDate': targetDate,
      };

  static BucketListItem fromJson(Map<String, dynamic> j) => BucketListItem(
        id: j['id'] as String,
        title: j['title'] as String,
        category: j['category'] as String,
        isCompleted: (j['isCompleted'] as bool?) ?? false,
        completedDate: _dt(j['completedDate']),
        note: j['note'] as String?,
        targetDate: j['targetDate'] as String?,
      );
}

extension LoveNoteItemJson on LoveNoteItem {
  Map<String, dynamic> toJson() => {
        'id': id,
        'senderName': senderName,
        'title': title,
        'content': content,
        'colorHex': colorHex,
        'createdAt': createdAt.toIso8601String(),
        'unlockDate': unlockDate?.toIso8601String(),
        // Absolute unlock time for the server-side "capsule opened" push.
        'unlockAtMs': unlockDate?.millisecondsSinceEpoch,
        'isOpened': isOpened,
        if (isSealed) 'sealed': true,
      };

  static LoveNoteItem fromJson(Map<String, dynamic> j) => LoveNoteItem(
        id: j['id'] as String,
        senderName: j['senderName'] as String,
        title: j['title'] as String,
        content: j['content'] as String,
        colorHex: j['colorHex'] as int,
        createdAt: DateTime.parse(j['createdAt'] as String),
        // The absolute time keeps both partners (in any time zone) and the
        // server push in sync; older notes only have the local date.
        unlockDate: j['unlockAtMs'] is int
            ? DateTime.fromMillisecondsSinceEpoch(j['unlockAtMs'] as int)
            : _dt(j['unlockDate']),
        isOpened: (j['isOpened'] as bool?) ?? false,
        isSealed: (j['sealed'] as bool?) ?? false,
      );
}

extension CalendarEventJson on CalendarEvent {
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'date': date.toIso8601String(),
        'category': category,
        'isAllDay': isAllDay,
      };

  static CalendarEvent fromJson(Map<String, dynamic> j) => CalendarEvent(
        id: j['id'] as String,
        title: j['title'] as String,
        description: j['description'] as String?,
        date: DateTime.parse(j['date'] as String),
        category: (j['category'] as String?) ?? 'date',
        isAllDay: (j['isAllDay'] as bool?) ?? false,
      );
}

extension TaskItemJson on TaskItem {
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'isCompleted': isCompleted,
        'assignedTo': assignedTo,
        'dueDate': dueDate?.toIso8601String(),
        if (completedBy != null) 'completedBy': completedBy,
      };

  static TaskItem fromJson(Map<String, dynamic> j) => TaskItem(
        id: j['id'] as String,
        title: j['title'] as String,
        isCompleted: (j['isCompleted'] as bool?) ?? false,
        assignedTo: (j['assignedTo'] as String?) ?? 'both',
        dueDate: _dt(j['dueDate']),
        completedBy: j['completedBy'] as String?,
      );
}

extension ShoppingItemJson on ShoppingItem {
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isBought': isBought,
        'category': category,
        'addedBy': addedBy,
        'quantity': quantity,
        if (completedBy != null) 'completedBy': completedBy,
      };

  static ShoppingItem fromJson(Map<String, dynamic> j) => ShoppingItem(
        id: j['id'] as String,
        name: j['name'] as String,
        isBought: (j['isBought'] as bool?) ?? false,
        category: (j['category'] as String?) ?? 'market',
        addedBy: (j['addedBy'] as String?) ?? '',
        quantity: ((j['quantity'] as num?)?.toInt() ?? 1).clamp(1, 99),
        completedBy: j['completedBy'] as String?,
      );
}

extension WatchlistItemJson on WatchlistItem {
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'platform': platform,
        'isWatched': isWatched,
        'rating': rating,
        'ratings': ratings,
        if (note != null) 'note': note,
        'addedBy': addedBy,
      };

  static WatchlistItem fromJson(Map<String, dynamic> j) => WatchlistItem(
        id: j['id'] as String,
        title: j['title'] as String,
        type: (j['type'] as String?) ?? 'movie',
        platform: (j['platform'] as String?) ?? '',
        isWatched: (j['isWatched'] as bool?) ?? false,
        rating: (j['rating'] as num?)?.toDouble() ?? 0.0,
        ratings: {
          if (j['ratings'] is Map)
            for (final e in (j['ratings'] as Map).entries)
              if (e.key is String && e.value is num && (e.value as num) >= 1 && (e.value as num) <= 5)
                e.key as String: (e.value as num).toInt(),
        },
        note: j['note'] as String?,
        addedBy: (j['addedBy'] as String?) ?? '',
      );
}
