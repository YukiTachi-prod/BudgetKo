import 'package:intl/intl.dart';

enum AnalyticsFilterType {
  today,
  last7Days,
  last30Days,
  lastXDays,
  customRange,
}

DateTime analyticsDateOnly(DateTime date) =>
    DateTime(date.year, date.month, date.day);

DateTime analyticsAddCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

int analyticsInclusiveDays(DateTime start, DateTime end) {
  final s = DateTime.utc(start.year, start.month, start.day);
  final e = DateTime.utc(end.year, end.month, end.day);
  return e.difference(s).inDays + 1;
}

class AnalyticsDateRange {
  final DateTime start;
  final DateTime end;

  AnalyticsDateRange({required DateTime start, required DateTime end})
    : start = analyticsDateOnly(start),
      end = analyticsDateOnly(end);

  int get dayCount => analyticsInclusiveDays(start, end);

  bool get isSingleDay => dayCount <= 1;

  bool contains(DateTime date) {
    final day = analyticsDateOnly(date);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  AnalyticsDateRange get priorRange {
    final days = dayCount;
    final priorEnd = analyticsAddCalendarDays(start, -1);
    final priorStart = analyticsAddCalendarDays(start, -days);
    return AnalyticsDateRange(start: priorStart, end: priorEnd);
  }

  DateTime clampDate(DateTime date) {
    final day = analyticsDateOnly(date);
    if (day.isBefore(start)) return start;
    if (day.isAfter(end)) return end;
    return day;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AnalyticsDateRange && start == other.start && end == other.end;

  @override
  int get hashCode => Object.hash(start, end);
}

class AnalyticsDateFilter {
  final AnalyticsFilterType type;
  final int customDays;
  final DateTime? customStart;
  final DateTime? customEnd;

  const AnalyticsDateFilter({
    required this.type,
    this.customDays = 14,
    this.customStart,
    this.customEnd,
  });

  const AnalyticsDateFilter.today()
    : type = AnalyticsFilterType.today,
      customDays = 14,
      customStart = null,
      customEnd = null;

  const AnalyticsDateFilter.last7Days()
    : type = AnalyticsFilterType.last7Days,
      customDays = 14,
      customStart = null,
      customEnd = null;

  const AnalyticsDateFilter.last30Days()
    : type = AnalyticsFilterType.last30Days,
      customDays = 14,
      customStart = null,
      customEnd = null;

  const AnalyticsDateFilter.lastXDays(int days)
    : type = AnalyticsFilterType.lastXDays,
      customDays = days < 1 ? 1 : days,
      customStart = null,
      customEnd = null;

  const AnalyticsDateFilter.customRange({DateTime? start, DateTime? end})
    : type = AnalyticsFilterType.customRange,
      customDays = 14,
      customStart = start,
      customEnd = end;

  int get effectiveCustomDays => customDays < 1 ? 1 : customDays;

  static AnalyticsDateRange? dataWindowFromDates(Iterable<DateTime> dates) {
    DateTime? minDate;
    DateTime? maxDate;
    for (final raw in dates) {
      final d = analyticsDateOnly(raw);
      if (minDate == null || d.isBefore(minDate)) {
        minDate = d;
      }
      if (maxDate == null || d.isAfter(maxDate)) {
        maxDate = d;
      }
    }
    if (minDate == null || maxDate == null) return null;
    return AnalyticsDateRange(start: minDate, end: maxDate);
  }

  AnalyticsDateRange? resolveRange({
    DateTime? now,
    AnalyticsDateRange? dataWindow,
  }) {
    final today = analyticsDateOnly(now ?? DateTime.now());
    switch (type) {
      case AnalyticsFilterType.today:
        return AnalyticsDateRange(start: today, end: today);
      case AnalyticsFilterType.last7Days:
        return AnalyticsDateRange(
          start: analyticsAddCalendarDays(today, -6),
          end: today,
        );
      case AnalyticsFilterType.last30Days:
        return AnalyticsDateRange(
          start: analyticsAddCalendarDays(today, -29),
          end: today,
        );
      case AnalyticsFilterType.lastXDays:
        final days = effectiveCustomDays;
        return AnalyticsDateRange(
          start: analyticsAddCalendarDays(today, -(days - 1)),
          end: today,
        );
      case AnalyticsFilterType.customRange:
        if (dataWindow == null) {
          if (customStart != null && customEnd != null) {
            final s = analyticsDateOnly(customStart!);
            final e = analyticsDateOnly(customEnd!);
            return s.isAfter(e)
                ? AnalyticsDateRange(start: e, end: s)
                : AnalyticsDateRange(start: s, end: e);
          }
          return null;
        }
        final clampedStart = dataWindow.clampDate(
          customStart ?? dataWindow.start,
        );
        final clampedEnd = dataWindow.clampDate(customEnd ?? dataWindow.end);
        if (clampedStart.isAfter(clampedEnd)) {
          return AnalyticsDateRange(start: clampedStart, end: clampedStart);
        }
        return AnalyticsDateRange(start: clampedStart, end: clampedEnd);
    }
  }

  bool contains(
    DateTime date, {
    DateTime? now,
    AnalyticsDateRange? dataWindow,
  }) {
    final range = resolveRange(now: now, dataWindow: dataWindow);
    if (range == null) return false;
    return range.contains(date);
  }

  String label({DateTime? now, AnalyticsDateRange? dataWindow}) {
    switch (type) {
      case AnalyticsFilterType.today:
        return 'Today';
      case AnalyticsFilterType.last7Days:
        return 'Last 7 Days';
      case AnalyticsFilterType.last30Days:
        return 'Last 30 Days';
      case AnalyticsFilterType.lastXDays:
        final days = effectiveCustomDays;
        return 'Last $days ${days == 1 ? 'Day' : 'Days'}';
      case AnalyticsFilterType.customRange:
        final range = resolveRange(now: now, dataWindow: dataWindow);
        if (range == null) return 'Custom Range';
        if (range.start == range.end) {
          return DateFormat('MMM d, y').format(range.start);
        }
        if (range.start.year == range.end.year) {
          return '${DateFormat('MMM d').format(range.start)} – ${DateFormat('MMM d').format(range.end)}';
        }
        return '${DateFormat('MMM d, y').format(range.start)} – ${DateFormat('MMM d, y').format(range.end)}';
    }
  }

  String priorPeriodLabel() {
    switch (type) {
      case AnalyticsFilterType.today:
        return 'yesterday';
      case AnalyticsFilterType.last7Days:
        return 'prior 7 days';
      case AnalyticsFilterType.last30Days:
        return 'prior 30 days';
      case AnalyticsFilterType.lastXDays:
        final days = effectiveCustomDays;
        return days == 1 ? 'yesterday' : 'prior $days days';
      case AnalyticsFilterType.customRange:
        return 'prior period';
    }
  }
}
