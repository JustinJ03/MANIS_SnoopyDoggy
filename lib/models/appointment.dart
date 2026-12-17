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
    required this.depositStatus,
    this.bookingSource = 'WhatsApp',
    this.createdAt,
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

  /// Not a column: derived from the status and any `deposit_proofs` row whose
  /// `booking_id` is this appointment.
  final DepositStatus depositStatus;

  /// On-device cache format (NFR-SUS-03), not the API's.
  Map<String, Object?> toJson() => {
    'appointment_id': appointmentId,
    'customer_id': customerId,
    'service_id': serviceId,
    'start_at': startAt.toIso8601String(),
    'end_at': endAt.toIso8601String(),
    'created_at': createdAt?.toIso8601String(),
    'status': status.name,
    'deposit_status': depositStatus.name,
    'booking_source': bookingSource,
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
    depositStatus: DepositStatus.values.byName(j['deposit_status'] as String),
    bookingSource: (j['booking_source'] as String?) ?? 'WhatsApp',
  );

  /// The only way to change status, so BR-07 is enforced in one place.
  /// Confirming marks the deposit received unless [depositStatus] says otherwise.
  Appointment moveTo(AppointmentStatus next, {DepositStatus? depositStatus}) {
    if (!status.canMoveTo(next)) {
      throw StateError('Cannot change ${status.label} to ${next.label}.');
    }
    return Appointment(
      appointmentId: appointmentId,
      customerId: customerId,
      serviceId: serviceId,
      startAt: startAt,
      endAt: endAt,
      createdAt: createdAt,
      status: next,
      bookingSource: bookingSource,
      depositStatus:
          depositStatus ??
          (next == AppointmentStatus.confirmed
              ? DepositStatus.received
              : this.depositStatus),
    );
  }
}

/// Free slots for one day's appointments (BR-02: Pending and Confirmed count).
int freeSlots(Iterable<Appointment> day) =>
    (dailyCap - day.where((a) => a.status.holdsSlot).length).clamp(0, dailyCap);
