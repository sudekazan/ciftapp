import 'package:ciftapp/core/models/love_note_item.dart';
import 'package:ciftapp/core/models/memory_item.dart';
import 'package:ciftapp/core/models/plan_item.dart';
import 'package:ciftapp/features/plans/calendar_entries.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<CalendarEntryKind> kinds(List<CalendarEntry> e) => e.map((x) => x.kind).toList();

  test('anniversaries repeat every year and count the years, not the start day', () {
    final e = calendarEntries(
      from: DateTime(2024, 1, 1),
      to: DateTime(2027, 1, 1),
      relationshipStart: DateTime(2024, 5, 10),
    );
    expect(e.map((x) => x.day), [DateTime(2025, 5, 10), DateTime(2026, 5, 10)]);
    expect(e.map((x) => x.years), [1, 2]);
  });

  test('birthdays repeat yearly; 29 February falls on the 28th in other years', () {
    final e = calendarEntries(
      from: DateTime(2026, 1, 1),
      to: DateTime(2027, 1, 1),
      myBirthday: DateTime(2000, 2, 29),
      partnerBirthday: DateTime(1999, 7, 3),
    );
    expect(e.map((x) => x.day), [DateTime(2026, 2, 28), DateTime(2026, 7, 3)]);
    expect(e.map((x) => x.isMine), [true, false]);
  });

  test('yearly countdowns repeat, one-off countdowns do not', () {
    final e = calendarEntries(
      from: DateTime(2027, 1, 1),
      to: DateTime(2028, 1, 1),
      countdowns: [
        CountdownEvent(id: 'a', titleTr: 'Yıllık', titleEn: 'Yearly', targetDate: DateTime(2025, 3, 1), repeat: CountdownRepeat.yearly),
        CountdownEvent(id: 'b', titleTr: 'Tek', titleEn: 'Once', targetDate: DateTime(2026, 3, 1)),
      ],
    );
    expect(e.map((x) => x.countdown!.id), ['a']);
    expect(e.single.day, DateTime(2027, 3, 1));
  });

  test('monthly and weekly countdowns repeat from their first day on', () {
    final e = calendarEntries(
      from: DateTime(2026, 1, 1),
      to: DateTime(2026, 4, 1),
      countdowns: [
        CountdownEvent(
            id: 'm', titleTr: 'Ay dönümü', titleEn: 'Monthiversary', targetDate: DateTime(2025, 10, 31), repeat: CountdownRepeat.monthly),
        CountdownEvent(
            id: 'w', titleTr: 'Film gecesi', titleEn: 'Movie night', targetDate: DateTime(2026, 3, 13), repeat: CountdownRepeat.weekly),
        CountdownEvent(
            id: 'later', titleTr: 'Sonra', titleEn: 'Later', targetDate: DateTime(2026, 3, 20), repeat: CountdownRepeat.monthly),
      ],
    );
    List<DateTime> days(String id) => [for (final x in e) if (x.countdown!.id == id) x.day];
    // The 31st falls back to the month's last day.
    expect(days('m'), [DateTime(2026, 1, 31), DateTime(2026, 2, 28), DateTime(2026, 3, 31)]);
    expect(days('w'), [DateTime(2026, 3, 13), DateTime(2026, 3, 20), DateTime(2026, 3, 27)]);
    expect(days('later'), [DateTime(2026, 3, 20)]);
  });

  test('weekly countdowns that started earlier keep their weekday', () {
    final e = calendarEntries(
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 15),
      countdowns: [
        CountdownEvent(id: 'w', titleTr: 'Cuma', titleEn: 'Friday', targetDate: DateTime(2026, 1, 2), repeat: CountdownRepeat.weekly),
      ],
    );
    expect(e.map((x) => x.day), [DateTime(2026, 12, 4), DateTime(2026, 12, 11)]);
  });

  test('range is [from, to) and entries are sorted by day and time', () {
    final e = calendarEntries(
      from: DateTime(2026, 12, 1),
      to: DateTime(2027, 1, 1),
      reunion: DateTime(2026, 12, 20, 18, 30),
      events: [
        CalendarEvent(id: 'late', title: 'Akşam', date: DateTime(2026, 12, 20, 21)),
        CalendarEvent(id: 'early', title: 'Sabah', date: DateTime(2026, 12, 20, 9)),
        CalendarEvent(id: 'out', title: 'Ocak', date: DateTime(2027, 1, 1)),
        CalendarEvent(id: 'first', title: 'İlk gün', date: DateTime(2026, 12, 1)),
      ],
    );
    expect(e.map((x) => x.event?.id ?? 'reunion'), ['first', 'early', 'reunion', 'late']);
    expect(e.first.time, isNull, reason: 'an event at midnight has no time');
  });

  test('capsules show on their unlock day; only open tasks with a due date', () {
    final e = calendarEntries(
      from: DateTime(2026, 12, 1),
      to: DateTime(2027, 1, 1),
      notes: [
        LoveNoteItem(id: 'c', senderName: 'A', title: 'Kapsül', content: '', colorHex: 0, createdAt: DateTime(2026),
            unlockDate: DateTime(2026, 12, 24, 10)),
        LoveNoteItem(id: 'n', senderName: 'A', title: 'Not', content: 'x', colorHex: 0, createdAt: DateTime(2026, 12, 5)),
      ],
      tasks: [
        TaskItem(id: 't1', title: 'Fatura', dueDate: DateTime(2026, 12, 15)),
        TaskItem(id: 't2', title: 'Bitti', dueDate: DateTime(2026, 12, 16), isCompleted: true),
        TaskItem(id: 't3', title: 'Tarihsiz'),
      ],
    );
    expect(kinds(e), [CalendarEntryKind.task, CalendarEntryKind.capsule]);
    expect(e.map((x) => x.title), ['Fatura', 'Kapsül']);
  });
}
