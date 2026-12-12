import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';

/// A month grid: arrows to change the month, a dot under days that hold
/// something, today outlined and the selected day filled.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.today,
    required this.selectedDay,
    required this.markedDays,
    required this.onMonthChanged,
    required this.onDayTapped,
  });

  /// Any day of the month shown.
  final DateTime month;
  final DateTime today;
  final DateTime? selectedDay;

  /// Days (dates without time) that get a dot.
  final Set<DateTime> markedDays;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDayTapped;

  static const double _cellHeight = 48;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final firstWeekday = MaterialLocalizations.of(context).firstDayOfWeekIndex; // 0 = Sunday
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    // Empty cells before the 1st (DateTime.weekday: Monday 1 … Sunday 7).
    final leading = (first.weekday % 7 - firstWeekday) % 7;
    final rows = ((leading + daysInMonth) / 7).ceil();
    final isThisMonth = month.year == today.year && month.month == today.month;

    // Weekday names starting from the locale's first day (5 Jan 2025 is a Sunday).
    final weekdays = [for (var i = 0; i < 7; i++) DateFormat.E(lang).format(DateTime(2025, 1, 5 + firstWeekday + i))];

    Widget dayCell(int day) {
      final date = DateTime(month.year, month.month, day);
      final isToday = DateUtils.isSameDay(date, today);
      final isSelected = selectedDay != null && DateUtils.isSameDay(date, selectedDay);
      final marked = markedDays.contains(date);
      final textColor = isSelected
          ? Colors.white
          : isToday
          ? AppColors.primaryTextOf(context)
          : date.isBefore(today)
          ? AppColors.textSecondaryOf(context)
          : theme.textTheme.bodyLarge?.color;
      return Semantics(
        button: true,
        selected: isSelected,
        label: DateFormat('d MMMM, EEEE', lang).format(date),
        hint: marked ? t.text('calendar_day_has_plans') : null,
        excludeSemantics: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => onDayTapped(date),
          child: SizedBox(
            height: _cellHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? AppColors.primaryDark : null,
                    border: isToday && !isSelected ? Border.all(color: AppColors.primary, width: 1.5) : null,
                  ),
                  child: Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isToday || isSelected ? FontWeight.bold : FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: marked ? AppColors.primary : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: t.text('calendar_prev_month'),
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => onMonthChanged(DateTime(month.year, month.month - 1)),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', lang).format(first),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if (!isThisMonth)
                  TextButton(
                    onPressed: () => onMonthChanged(DateTime(today.year, today.month)),
                    child: Text(t.text('calendar_today')),
                  ),
                IconButton(
                  tooltip: t.text('calendar_next_month'),
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => onMonthChanged(DateTime(month.year, month.month + 1)),
                ),
              ],
            ),
            // Cells have a fixed size: large text grows them only a little.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Column(
                children: [
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        for (final name in weekdays)
                          Expanded(
                            child: Text(
                              name,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (var r = 0; r < rows; r++)
                    Row(
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: Builder(
                              builder: (_) {
                                final day = r * 7 + c - leading + 1;
                                return day < 1 || day > daysInMonth
                                    ? const SizedBox(height: _cellHeight)
                                    : dayCell(day);
                              },
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
