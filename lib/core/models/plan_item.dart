class CalendarEvent {
  final String id;
  final String title;
  final String? description;
  final DateTime date;
  final String category; // 'date', 'travel', 'anniversary', 'reminder'
  final bool isAllDay;

  CalendarEvent({
    required this.id,
    required this.title,
    this.description,
    required this.date,
    this.category = 'date',
    this.isAllDay = false,
  });

  CalendarEvent copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? date,
    String? category,
    bool? isAllDay,
  }) {
    return CalendarEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      date: date ?? this.date,
      category: category ?? this.category,
      isAllDay: isAllDay ?? this.isAllDay,
    );
  }
}

class TaskItem {
  final String id;
  final String title;
  final bool isCompleted;
  final String? assignedTo; // 'me', 'partner', 'both'
  final DateTime? dueDate;

  /// Uid of the partner who completed it (for the optional "done" push).
  final String? completedBy;

  TaskItem({
    required this.id,
    required this.title,
    this.isCompleted = false,
    this.assignedTo = 'both',
    this.dueDate,
    this.completedBy,
  });

  TaskItem copyWith({
    String? id,
    String? title,
    bool? isCompleted,
    String? assignedTo,
    DateTime? dueDate,
    String? completedBy,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
      assignedTo: assignedTo ?? this.assignedTo,
      dueDate: dueDate ?? this.dueDate,
      completedBy: completedBy ?? this.completedBy,
    );
  }
}

class ShoppingItem {
  final String id;
  final String name;
  final bool isBought;
  final String category; // 'market', 'home', 'other'
  final String addedBy;

  /// How many (1 = no quantity shown).
  final int quantity;

  /// Uid of the partner who bought it (for the optional "bought" push).
  final String? completedBy;

  ShoppingItem({
    required this.id,
    required this.name,
    this.isBought = false,
    this.category = 'market',
    required this.addedBy,
    this.quantity = 1,
    this.completedBy,
  });

  ShoppingItem copyWith({
    String? id,
    String? name,
    bool? isBought,
    String? category,
    String? addedBy,
    int? quantity,
    String? completedBy,
  }) {
    return ShoppingItem(
      id: id ?? this.id,
      name: name ?? this.name,
      isBought: isBought ?? this.isBought,
      category: category ?? this.category,
      addedBy: addedBy ?? this.addedBy,
      quantity: quantity ?? this.quantity,
      completedBy: completedBy ?? this.completedBy,
    );
  }
}
