class BookingLimits {
  const BookingLimits({this.daily = 0, this.upcoming = 0});
  final int daily;
  final int upcoming;
}

class BookingEntry {
  const BookingEntry(this.id, this.date, this.status);
  final String id;
  final DateTime date;
  final String status;

  bool get countsForDay => status != 'ملغي' && status != 'لم يحضر';
  bool get active => countsForDay && status != 'مكتمل';
}

DateTime bookingDay(DateTime date) => DateTime(date.year, date.month, date.day);

Map<DateTime, int> bookingCounts(Iterable<BookingEntry> entries) {
  final counts = <DateTime, int>{};
  for (final entry in entries.where((e) => e.countsForDay)) {
    final day = bookingDay(entry.date);
    counts.update(day, (n) => n + 1, ifAbsent: () => 1);
  }
  return counts;
}

String? bookingLimitError({
  required DateTime date,
  required Iterable<BookingEntry> entries,
  required BookingLimits limits,
  required DateTime now,
  String? excludeId,
  String status = 'محجوز',
}) {
  final candidate = BookingEntry('', date, status);
  if (!candidate.countsForDay) return null;
  final others = entries.where((e) => e.id != excludeId);
  final daily = bookingCounts(others)[bookingDay(date)] ?? 0;
  if (limits.daily > 0 && daily >= limits.daily) {
    return 'بلغ هذا اليوم الحد الأقصى للحجوزات. اختر يوماً آخر.';
  }
  final upcoming = others
      .where((e) => e.active && !bookingDay(e.date).isBefore(bookingDay(now)))
      .length;
  if (limits.upcoming > 0 &&
      candidate.active &&
      !bookingDay(date).isBefore(bookingDay(now)) &&
      upcoming >= limits.upcoming) {
    return 'بلغ إجمالي الحجوزات النشطة القادمة الحد الأقصى.';
  }
  return null;
}
