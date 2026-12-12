import '../../core/models/love_note_item.dart';
import '../../core/models/memory_item.dart';
import '../../core/models/plan_item.dart';

/// What a day in the plans calendar holds.
enum CalendarEntryKind { reunion, event, anniversary, birthday, countdown, capsule, task }

/// One dated thing shown in the plans calendar. Texts are raw data; the
/// screen turns [kind] and [years] / [isMine] into localized labels.
class CalendarEntry {
  final CalendarEntryKind kind;

  /// The day, as a local date with no time.
  final DateTime day;

  /// The exact time, when the entry has one (reunion, timed events).
  final DateTime? time;

  /// Event, place, capsule or task title; empty for anniversaries
  /// and birthdays.
  final String title;
  final String? description;

  /// Anniversary: how many years together on [day].
  final int? years;

  /// Birthday: the user's own (true) or the partner's (false).
  final bool isMine;

  /// The user's own event, which can be deleted from the calendar.
  final CalendarEvent? event;

  /// The countdown, whose title is in both languages.
  final CountdownEvent? countdown;

  const CalendarEntry({
    required this.kind,
    required this.day,
    this.time,
    this.title = '',
    this.description,
    this.years,
    this.isMine = false,
    this.event,
    this.countdown,
  });
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool _isLeap(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

/// Day [d] of a month, or the month's last day when it is shorter
/// (31 January → 28 February), as for monthly special days.
DateTime _inMonth(int d, int y, int m) {
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, d > last ? last : d);
}

/// [d]'s month and day in year [y]; 29 February is the 28th in other years
/// (as for birthday notifications).
DateTime _inYear(DateTime d, int y) =>
    d.month == 2 && d.day == 29 && !_isLeap(y) ? DateTime(y, 2, 28) : DateTime(y, d.month, d.day);

/// Every entry whose day is in [from, to) (dates without time), sorted by
/// day, then by time, then by kind. Yearly days (anniversary, birthdays, yearly countdowns)
/// appear once in each year of the range; weekly and monthly countdowns on each
/// of their days in it, from their first date on.
List<CalendarEntry> calendarEntries({
  required DateTime from,
  required DateTime to,
  List<CalendarEvent> events = const [],
  DateTime? reunion,
  String? reunionPlace,
  DateTime? relationshipStart,
  DateTime? myBirthday,
  DateTime? partnerBirthday,
  List<CountdownEvent> countdowns = const [],
  List<LoveNoteItem> notes = const [],
  List<TaskItem> tasks = const [],
}) {
  final start = _dateOnly(from);
  final end = _dateOnly(to);
  bool inRange(DateTime day) => !day.isBefore(start) && day.isBefore(end);
  final entries = <CalendarEntry>[];

  void yearly(DateTime date, CalendarEntry Function(DateTime day, int year) make) {
    for (var y = start.year; y <= end.year; y++) {
      final day = _inYear(date, y);
      if (inRange(day)) entries.add(make(day, y));
    }
  }

  if (reunion != null && inRange(_dateOnly(reunion))) {
    entries.add(
      CalendarEntry(kind: CalendarEntryKind.reunion, day: _dateOnly(reunion), time: reunion, title: reunionPlace ?? ''),
    );
  }

  for (final e in events) {
    if (!inRange(_dateOnly(e.date))) continue;
    final hasTime = e.date.hour != 0 || e.date.minute != 0;
    entries.add(
      CalendarEntry(
        kind: CalendarEntryKind.event,
        day: _dateOnly(e.date),
        time: hasTime ? e.date : null,
        title: e.title,
        description: e.description,
        event: e,
      ),
    );
  }

  if (relationshipStart != null) {
    yearly(relationshipStart, (day, y) {
      return CalendarEntry(kind: CalendarEntryKind.anniversary, day: day, years: y - relationshipStart.year);
    });
    // The start day itself is not an anniversary.
    entries.removeWhere((e) => e.kind == CalendarEntryKind.anniversary && e.years! < 1);
  }

  if (myBirthday != null) {
    yearly(myBirthday, (day, _) => CalendarEntry(kind: CalendarEntryKind.birthday, day: day, isMine: true));
  }
  if (partnerBirthday != null) {
    yearly(partnerBirthday, (day, _) => CalendarEntry(kind: CalendarEntryKind.birthday, day: day));
  }

  for (final c in countdowns) {
    CalendarEntry make(DateTime day) => CalendarEntry(kind: CalendarEntryKind.countdown, day: day, countdown: c);
    final first = _dateOnly(c.targetDate);
    switch (c.repeat) {
      case CountdownRepeat.none:
        if (inRange(first)) entries.add(make(first));
      case CountdownRepeat.yearly:
        yearly(c.targetDate, (day, _) => make(day));
      case CountdownRepeat.monthly:
        // From the later of its first day and the range start, month by month.
        final from = first.isAfter(start) ? first : start;
        for (var m = DateTime(from.year, from.month); m.isBefore(end); m = DateTime(m.year, m.month + 1)) {
          final day = _inMonth(first.day, m.year, m.month);
          if (inRange(day) && !day.isBefore(first)) entries.add(make(day));
        }
      case CountdownRepeat.weekly:
        var day = first;
        if (day.isBefore(start)) {
          // Counted on UTC dates so a daylight saving change cannot skip a week.
          final gap = DateTime.utc(start.year, start.month, start.day)
              .difference(DateTime.utc(day.year, day.month, day.day))
              .inDays;
          final weeks = (gap + 6) ~/ 7;
          day = DateTime(day.year, day.month, day.day + weeks * 7);
        }
        for (; day.isBefore(end); day = DateTime(day.year, day.month, day.day + 7)) {
          if (inRange(day)) entries.add(make(day));
        }
    }
  }

  for (final n in notes) {
    final unlock = n.unlockDate;
    if (unlock == null || !inRange(_dateOnly(unlock))) continue;
    entries.add(CalendarEntry(kind: CalendarEntryKind.capsule, day: _dateOnly(unlock), title: n.title));
  }

  for (final t in tasks) {
    final due = t.dueDate;
    if (due == null || t.isCompleted || !inRange(_dateOnly(due))) continue;
    entries.add(CalendarEntry(kind: CalendarEntryKind.task, day: _dateOnly(due), title: t.title));
  }

  entries.sort((a, b) {
    final byDay = a.day.compareTo(b.day);
    if (byDay != 0) return byDay;
    final byTime = (a.time ?? a.day).compareTo(b.time ?? b.day);
    return byTime != 0 ? byTime : a.kind.index.compareTo(b.kind.index);
  });
  return entries;
}
