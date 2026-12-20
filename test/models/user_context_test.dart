import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TimeOfDayBucket', () {
    test('maps boundary hours to expected buckets', () {
      expect(TimeOfDayBucket.fromHour(0), TimeOfDayBucket.night);
      expect(TimeOfDayBucket.fromHour(4), TimeOfDayBucket.night);
      expect(TimeOfDayBucket.fromHour(5), TimeOfDayBucket.morning);
      expect(TimeOfDayBucket.fromHour(11), TimeOfDayBucket.morning);
      expect(TimeOfDayBucket.fromHour(12), TimeOfDayBucket.afternoon);
      expect(TimeOfDayBucket.fromHour(16), TimeOfDayBucket.afternoon);
      expect(TimeOfDayBucket.fromHour(17), TimeOfDayBucket.evening);
      expect(TimeOfDayBucket.fromHour(21), TimeOfDayBucket.evening);
      expect(TimeOfDayBucket.fromHour(22), TimeOfDayBucket.night);
      expect(TimeOfDayBucket.fromHour(23), TimeOfDayBucket.night);
    });

    test('rejects out-of-range hours', () {
      expect(() => TimeOfDayBucket.fromHour(-1), throwsAssertionError);
      expect(() => TimeOfDayBucket.fromHour(24), throwsAssertionError);
    });
  });

  group('UserContext', () {
    test('autoDetect derives temporal fields deterministically', () {
      // Monday, Dec 14, 2026 at 08:30
      final mondayMorning = DateTime(2026, 12, 14, 8, 30);
      final context = UserContext.autoDetect(
        now: mondayMorning,
        scrollSpeedPxPerSec: 320.5,
        previousScreen: '/home',
        sessionDepth: 3,
        customFeatures: const {'cart_items': 2.0},
      );

      expect(context.timestamp, mondayMorning);
      expect(context.timeOfDay, TimeOfDayBucket.morning);
      expect(context.dayOfWeek, DateTime.monday);
      expect(context.isWeekend, isFalse);
      expect(context.scrollSpeedPxPerSec, 320.5);
      expect(context.previousScreen, '/home');
      expect(context.sessionDepth, 3);
      expect(context.customFeatures, const {'cart_items': 2.0});
    });

    test('autoDetect detects default and custom regional weekends', () {
      // Friday, Dec 18, 2026 at 19:00
      final fridayEvening = DateTime(2026, 12, 18, 19);
      // Sunday, Dec 20, 2026 at 14:00
      final sundayAfternoon = DateTime(2026, 12, 20, 14);

      final defaultFriday = UserContext.autoDetect(now: fridayEvening);
      final defaultSunday = UserContext.autoDetect(now: sundayAfternoon);
      expect(defaultFriday.isWeekend, isFalse);
      expect(defaultSunday.isWeekend, isTrue);

      const menaWeekend = <int>{DateTime.friday, DateTime.saturday};
      final menaFriday = UserContext.autoDetect(
        now: fridayEvening,
        weekendDays: menaWeekend,
      );
      final menaSunday = UserContext.autoDetect(
        now: sundayAfternoon,
        weekendDays: menaWeekend,
      );
      expect(menaFriday.isWeekend, isTrue);
      expect(menaSunday.isWeekend, isFalse);
    });

    test('validates bounds via assertions', () {
      final now = DateTime(2026, 12, 14, 10);

      expect(
        () => UserContext(
          timestamp: now,
          timeOfDay: TimeOfDayBucket.morning,
          dayOfWeek: 0,
          isWeekend: false,
        ),
        throwsAssertionError,
      );
      expect(
        () => UserContext(
          timestamp: now,
          timeOfDay: TimeOfDayBucket.morning,
          dayOfWeek: 8,
          isWeekend: false,
        ),
        throwsAssertionError,
      );
      expect(
        () => UserContext(
          timestamp: now,
          timeOfDay: TimeOfDayBucket.morning,
          dayOfWeek: DateTime.monday,
          isWeekend: false,
          scrollSpeedPxPerSec: -5.0,
        ),
        throwsAssertionError,
      );
      expect(
        () => UserContext(
          timestamp: now,
          timeOfDay: TimeOfDayBucket.morning,
          dayOfWeek: DateTime.monday,
          isWeekend: false,
          sessionDepth: -1,
        ),
        throwsAssertionError,
      );
    });

    test('copyWith updates fields and supports clearing previousScreen', () {
      final original = UserContext.autoDetect(
        now: DateTime(2026, 12, 14, 15),
        previousScreen: '/offers',
        sessionDepth: 2,
      );

      final updated = original.copyWith(
        scrollSpeedPxPerSec: 650.0,
        sessionDepth: 4,
        clearPreviousScreen: true,
      );

      expect(updated.scrollSpeedPxPerSec, 650.0);
      expect(updated.sessionDepth, 4);
      expect(updated.previousScreen, isNull);
      expect(updated.timestamp, original.timestamp);
      expect(updated.timeOfDay, original.timeOfDay);
    });

    test('round-trips cleanly through toJson and fromJson', () {
      final original = UserContext.autoDetect(
        now: DateTime(2026, 12, 14, 20, 15),
        scrollSpeedPxPerSec: 412.25,
        previousScreen: '/wallet',
        sessionDepth: 5,
        customFeatures: const {'is_vip': 1.0, 'loyalty_tier': 3.0},
      );

      final restored = UserContext.fromJson(original.toJson());
      expect(restored, equals(original));
      expect(restored.hashCode, equals(original.hashCode));
    });
  });
}
