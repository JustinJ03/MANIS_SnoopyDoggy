import 'enums.dart';

/// BR-01: at most five bookings per day.
const dailyCap = 5;

class Appointment {
  const Appointment({
    required this.appointmentId,
    required this.customerId,
    required this.serviceId,
    this.designId,
    required this.startAt,
    required this.endAt,
    required this.status,
    required this.depositStatus,
  });

  final String appointmentId, customerId, serviceId;
  final String? designId;

  /// Stored in UTC; shown in Malaysia time via formatters.dart.
  final DateTime startAt, endAt;
  final AppointmentStatus status;
  final DepositStatus depositStatus;

  /// On-device cache format (NFR-SUS-03), not the API's.
  Map<String, Object?> toJson() => {
    'appointment_id': appointmentId,
    'customer_id': customerId,
    'service_id': serviceId,
    'design_id': designId,
    'start_at': startAt.toIso8601String(),
    'end_at': endAt.toIso8601String(),
    'status': status.name,
    'deposit_status': depositStatus.name,
  };

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
    appointmentId: j['appointment_id'] as String,
    customerId: j['customer_id'] as String,
    serviceId: j['service_id'] as String,
    designId: j['design_id'] as String?,
    startAt: DateTime.parse(j['start_at'] as String),
    endAt: DateTime.parse(j['end_at'] as String),
    status: AppointmentStatus.values.byName(j['status'] as String),
    depositStatus: DepositStatus.values.byName(j['deposit_status'] as String),
  );

  /// The only way to change status, so BR-07 is enforced in one place.
  Appointment moveTo(AppointmentStatus next, {DepositStatus? depositStatus}) {
    if (!status.canMoveTo(next)) {
      throw StateError('Cannot change ${status.label} to ${next.label}.');
    }
    return Appointment(
      appointmentId: appointmentId,
      customerId: customerId,
      serviceId: serviceId,
      designId: designId,
      startAt: startAt,
      endAt: endAt,
      status: next,
      depositStatus: depositStatus ?? this.depositStatus,
    );
  }
}

/// Free slots for one day's appointments (BR-02: Pending and Confirmed count).
int freeSlots(Iterable<Appointment> day) =>
    (dailyCap - day.where((a) => a.status.holdsSlot).length).clamp(0, dailyCap);
