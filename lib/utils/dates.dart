import 'package:intl/intl.dart';

/// A calendar month, used as the unit for the whole ledger.
class MonthKey implements Comparable<MonthKey> {
  const MonthKey(this.year, this.month) : assert(month >= 1 && month <= 12);

  factory MonthKey.of(DateTime date) => MonthKey(date.year, date.month);

  factory MonthKey.current() => MonthKey.of(DateTime.now());

  /// Parses the storage format `2026-11`.
  factory MonthKey.parse(String value) {
    final parts = value.split('-');
    return MonthKey(int.parse(parts[0]), int.parse(parts[1]));
  }

  final int year;
  final int month;

  String get key => '$year-${month.toString().padLeft(2, '0')}';

  MonthKey get previous =>
      month == 1 ? MonthKey(year - 1, 12) : MonthKey(year, month - 1);

  MonthKey get next =>
      month == 12 ? MonthKey(year + 1, 1) : MonthKey(year, month + 1);

  DateTime get start => DateTime(year, month, 1);

  /// The last day of the month at 00:00.
  DateTime get end => DateTime(year, month + 1, 0);

  int get daysInMonth => end.day;

  bool contains(DateTime date) => date.year == year && date.month == month;

  String get label => DateFormat('MMMM yyyy').format(start);

  String get shortMonth => DateFormat('MMM').format(start);

  String get shortLabel => DateFormat('MMM yy').format(start);

  int get index => year * 12 + (month - 1);

  bool operator <(MonthKey other) => compareTo(other) < 0;

  bool operator >(MonthKey other) => compareTo(other) > 0;

  bool operator <=(MonthKey other) => compareTo(other) <= 0;

  bool operator >=(MonthKey other) => compareTo(other) >= 0;

  @override
  int compareTo(MonthKey other) => index.compareTo(other.index);

  @override
  bool operator ==(Object other) =>
      other is MonthKey && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => key;
}

String formatDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String value) {
  final parts = value.split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String formatDayHeader(DateTime date) => DateFormat('EEE, d MMM').format(date);
