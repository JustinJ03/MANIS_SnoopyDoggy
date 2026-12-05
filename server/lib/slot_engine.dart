import 'models.dart';
import 'store.dart';

class BookingValidationException implements Exception {
  const BookingValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Deterministic slot-availability & booking validation engine (UTC+8 / MYT).
///
/// Rules enforced:
/// - Operating hours: 08:00 – 21:00 MYT (UTC+8).
/// - Lead time: >= 3 hours from [now].
/// - Daily cap: at most 5 Pending or Confirmed appointments per MYT day.
/// - Non-overlapping 2–3 hour blocks (120–180 min) based on `service.durationMax`,
///   checked against Confirmed appointments (Pending slots remain unblocked
///   until owner approval).
class SlotAvailabilityEngine {
  SlotAvailabilityEngine(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final BookingStore _store;
  final DateTime Function() _clock;

  static const int openHourMyt = 8;
  static const int closeHourMyt = 21;
  static const Duration minLeadTime = Duration(hours: 3);
  static const Duration mytOffset = Duration(hours: 8);

  /// Parses `YYYY-MM-DD` as a MYT calendar date.
  static DateTime? parseMytDate(String raw) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw.trim());
    if (match == null) return null;
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final dt = DateTime.utc(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) return null;
    return dt;
  }

  /// Converts a MYT `(year, month, day, hour, minute)` into UTC [DateTime].
  static DateTime mytToUtc(
    int year,
    int month,
    int day,
    int hour,
    int minute,
  ) => DateTime.utc(year, month, day, hour, minute).subtract(mytOffset);

  Future<List<TimeSlot>> getAvailableSlots({
    required DateTime mytDate,
    required ServiceItem service,
  }) async {
    if (!service.isActive) return const [];

    final duration = service.durationMax.clamp(
      minServiceDurationMinutes,
      maxServiceDurationMinutes,
    );
    final dayAppointments = await _store.listAppointmentsForMytDay(mytDate);

    // BR-01 / BR-02: Pending + Confirmed count toward the 5/day cap.
    final activeCount = dayAppointments
        .where((a) => a.status.holdsDailyCap)
        .length;
    if (activeCount >= dailyBookingCap) return const [];

    final confirmed = dayAppointments
        .where((a) => a.status.blocksTimeSlot)
        .toList();
    final nowUtc = _clock().toUtc();
    final earliestStartUtc = nowUtc.add(minLeadTime);

    final slots = <TimeSlot>[];
    final closeUtc = mytToUtc(
      mytDate.year,
      mytDate.month,
      mytDate.day,
      closeHourMyt,
      0,
    );

    for (var hour = openHourMyt; hour < closeHourMyt; hour++) {
      final startUtc = mytToUtc(
        mytDate.year,
        mytDate.month,
        mytDate.day,
        hour,
        0,
      );
      final endUtc = startUtc.add(Duration(minutes: duration));

      if (endUtc.isAfter(closeUtc)) continue;
      if (startUtc.isBefore(earliestStartUtc)) continue;

      final overlapsConfirmed = confirmed.any(
        (a) => startUtc.isBefore(a.endAt) && endUtc.isAfter(a.startAt),
      );
      if (!overlapsConfirmed) {
        slots.add(TimeSlot(startAt: startUtc, endAt: endUtc));
      }
    }

    return slots;
  }

  Future<({DateTime startAt, DateTime endAt})> validateBookingSlot({
    required ServiceItem service,
    required DateTime startAtUtc,
  }) async {
    if (!service.isActive) {
      throw const BookingValidationException('Selected service is not active.');
    }

    final duration = service.durationMax.clamp(
      minServiceDurationMinutes,
      maxServiceDurationMinutes,
    );
    final endAtUtc = startAtUtc.add(Duration(minutes: duration));

    final mytStart = startAtUtc.toUtc().add(mytOffset);
    final mytEnd = endAtUtc.toUtc().add(mytOffset);

    final openUtc = mytToUtc(
      mytStart.year,
      mytStart.month,
      mytStart.day,
      openHourMyt,
      0,
    );
    final closeUtc = mytToUtc(
      mytStart.year,
      mytStart.month,
      mytStart.day,
      closeHourMyt,
      0,
    );

    if (mytStart.year != mytEnd.year ||
        mytStart.month != mytEnd.month ||
        mytStart.day != mytEnd.day ||
        startAtUtc.isBefore(openUtc) ||
        endAtUtc.isAfter(closeUtc)) {
      throw const BookingValidationException(
        'Slot must fall within operating hours (08:00 – 21:00 UTC+8).',
      );
    }

    final nowUtc = _clock().toUtc();
    if (startAtUtc.isBefore(nowUtc.add(minLeadTime))) {
      throw const BookingValidationException(
        'Bookings require at least 3 hours advance notice.',
      );
    }

    final dayAppointments = await _store.listAppointmentsForMytDay(mytStart);
    final activeCount = dayAppointments
        .where((a) => a.status.holdsDailyCap)
        .length;
    if (activeCount >= dailyBookingCap) {
      throw const BookingValidationException(
        'Daily booking cap (5) reached for this date.',
      );
    }

    final overlapsConfirmed = dayAppointments
        .where((a) => a.status.blocksTimeSlot)
        .any(
          (a) => startAtUtc.isBefore(a.endAt) && endAtUtc.isAfter(a.startAt),
        );
    if (overlapsConfirmed) {
      throw const BookingValidationException(
        'Selected time overlaps an existing confirmed appointment.',
      );
    }

    return (startAt: startAtUtc, endAt: endAtUtc);
  }
}
