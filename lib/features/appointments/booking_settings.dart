import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'booking_policy.dart';

class BookingSettings {
  static const _storage = FlutterSecureStorage();
  static final limits = ValueNotifier(const BookingLimits());

  static Future<void> load() async {
    try {
      final daily =
          int.tryParse(await _storage.read(key: 'booking_daily_limit') ?? '') ??
          0;
      final upcoming =
          int.tryParse(
            await _storage.read(key: 'booking_upcoming_limit') ?? '',
          ) ??
          0;
      limits.value = BookingLimits(
        daily: daily.clamp(0, 9999),
        upcoming: upcoming.clamp(0, 9999),
      );
    } catch (_) {}
  }

  static Future<void> save(BookingLimits value) async {
    await _storage.write(
      key: 'booking_daily_limit',
      value: value.daily.toString(),
    );
    await _storage.write(
      key: 'booking_upcoming_limit',
      value: value.upcoming.toString(),
    );
    limits.value = value;
  }
}
