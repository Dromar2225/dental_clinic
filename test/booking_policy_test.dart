import 'package:dental_clinic/features/appointments/booking_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 25, 10);
  final tomorrow = DateTime(2026, 12, 26, 11);
  final entries = [
    BookingEntry('a', today, 'مؤكد'),
    BookingEntry('b', today.add(const Duration(hours: 2)), 'مكتمل'),
    BookingEntry('c', today, 'ملغي'),
    BookingEntry('d', tomorrow, 'محجوز'),
    BookingEntry('e', tomorrow, 'لم يحضر'),
  ];

  test('calendar counts exclude cancelled and no-show appointments', () {
    expect(bookingCounts(entries), {
      bookingDay(today): 2,
      bookingDay(tomorrow): 1,
    });
  });

  test('daily limit applies and editing excludes the current booking', () {
    expect(
      bookingLimitError(
        date: today,
        entries: entries,
        limits: const BookingLimits(daily: 2),
        now: today,
      ),
      isNotNull,
    );
    expect(
      bookingLimitError(
        date: today,
        entries: entries,
        limits: const BookingLimits(daily: 2),
        now: today,
        excludeId: 'a',
      ),
      isNull,
    );
  });

  test('upcoming limit counts active bookings only', () {
    expect(
      bookingLimitError(
        date: tomorrow,
        entries: entries,
        limits: const BookingLimits(upcoming: 2),
        now: today,
      ),
      isNotNull,
    );
    expect(
      bookingLimitError(
        date: tomorrow,
        entries: entries,
        limits: const BookingLimits(upcoming: 2),
        now: today,
        excludeId: 'd',
      ),
      isNull,
    );
    expect(
      bookingLimitError(
        date: tomorrow,
        entries: entries,
        limits: const BookingLimits(),
        now: today,
      ),
      isNull,
    );
  });
}
