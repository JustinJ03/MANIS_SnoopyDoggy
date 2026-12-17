import 'enums.dart';

/// BR-01: at most five bookings per day.
const dailyCap = 5;

/// A row of `public.appointments`.
class Appointment {
  const Appointment({
    required this.appointmentId,
    required this.customerId,
    required this.serviceId,
    required this.startAt,
    required this.endAt,
    required this.status,
    this.bookingSource = 'WhatsApp',
    this.createdAt,
    this.requestedStartAt,
    this.requestedEndAt,
  });

  final String appointmentId, serviceId;

  /// Nullable in the schema, e.g. a walk-in the bot didn't link to a customer.
  final String? customerId;

  /// Stored in UTC; shown in Malaysia time via formatters.dart.
  final DateTime startAt, endAt;
  final DateTime? createdAt;
  final AppointmentStatus status;

  /// Origin of the booking (`WhatsApp` or `Manual Booking`).
  final String bookingSource;

  /// The new time a customer asked for ([AppointmentStatus.rescheduleRequested]),
  /// UTC: `requested_start_at` / `requested_end_at`.
  final DateTime? requestedStartAt, requestedEndAt;

  /// On-device cache format (NFR-SUS-03), not the API's. Older caches also
  /// hold `deposit_status`, which is ignored.
  Map<String, Object?> toJson() => {
    'appointment_id': appointmentId,
    'customer_id': customerId,
    'service_id': serviceId,
    'start_at': startAt.toIso8601String(),
    'end_at': endAt.toIso8601String(),
    'created_at': createdAt?.toIso8601String(),
    'status': status.name,
    'booking_source': bookingSource,
    'requested_start_at': requestedStartAt?.toIso8601String(),
    'requested_end_at': requestedEndAt?.toIso8601String(),
  };

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
    appointmentId: j['appointment_id'] as String,
    customerId: j['customer_id'] as String?,
    serviceId: j['service_id'] as String,
    startAt: DateTime.parse(j['start_at'] as String),
    endAt: DateTime.parse(j['end_at'] as String),
    createdAt: switch (j['created_at']) {
      final String s => DateTime.parse(s),
      _ => null,
    },
    status: AppointmentStatus.values.byName(j['status'] as String),
    bookingSource: (j['booking_source'] as String?) ?? 'WhatsApp',
    requestedStartAt: _time(j['requested_start_at']),
    requestedEndAt: _time(j['requested_end_at']),
  );

  static DateTime? _time(Object? raw) =>
      raw is String ? DateTime.tryParse(raw)?.toUtc() : null;

  /// The only way to change status, so BR-07 is enforced in one place.
  /// Leaving a reschedule request drops the requested time.
  Appointment moveTo(AppointmentStatus next) {
    if (!status.canMoveTo(next)) {
      throw StateError('Cannot change ${status.label} to ${next.label}.');
    }
    final keepRequest = next == AppointmentStatus.rescheduleRequested;
    return Appointment(
      appointmentId: appointmentId,
      customerId: customerId,
      serviceId: serviceId,
      startAt: startAt,
      endAt: endAt,
      createdAt: createdAt,
      status: next,
      bookingSource: bookingSource,
      requestedStartAt: keepRequest ? requestedStartAt : null,
      requestedEndAt: keepRequest ? requestedEndAt : null,
    );
  }

  /// Owner confirms a reschedule request: the booking moves to the requested
  /// time and is Confirmed again. Throws [StateError] when there is no
  /// pending reschedule request.
  Appointment rescheduled() {
    final (start, end) = (requestedStartAt, requestedEndAt);
    if (status != AppointmentStatus.rescheduleRequested ||
        start == null ||
        end == null) {
      throw StateError('No reschedule request to confirm.');
    }
    return Appointment(
      appointmentId: appointmentId,
      customerId: customerId,
      serviceId: serviceId,
      startAt: start,
      endAt: end,
      createdAt: createdAt,
      status: AppointmentStatus.confirmed,
      bookingSource: bookingSource,
    );
  }
}

/// Free slots for one day's appointments (BR-01/BR-02): every booking that
/// isn't cancelled counts, including completed visits.
int freeSlots(Iterable<Appointment> day) =>
    (dailyCap - day.where((a) => a.status.usesSlot).length).clamp(0, dailyCap);
