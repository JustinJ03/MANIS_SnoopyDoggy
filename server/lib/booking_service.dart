import 'models.dart';
import 'slot_engine.dart';
import 'store.dart';

class BookingNotFoundException implements Exception {
  const BookingNotFoundException(this.message);
  final String message;
}

class CancellationResult {
  const CancellationResult({
    required this.appointment,
    required this.warning,
    required this.depositForfeitedRm,
  });

  final Appointment appointment;
  final String warning;
  final int depositForfeitedRm;

  Map<String, Object?> toJson() => {
    'appointment': appointment.toJson(),
    'warning': warning,
    'deposit_forfeited_rm': depositForfeitedRm,
  };
}

class RescheduleEscalationResult {
  const RescheduleEscalationResult({
    required this.appointment,
    required this.escalatedToOwner,
    required this.message,
  });

  final Appointment appointment;
  final bool escalatedToOwner;
  final String message;

  Map<String, Object?> toJson() => {
    'appointment': appointment.toJson(),
    'escalated_to_owner': escalatedToOwner,
    'message': message,
  };
}

/// Shared deterministic booking mutations used by both REST and WhatsApp channels.
class BookingService {
  BookingService(this._store, this._engine, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final BookingStore _store;
  final SlotAvailabilityEngine _engine;
  final DateTime Function() _clock;

  static const String nonRefundableDepositWarning =
      'Note: Any RM$depositAmountRm booking deposit paid is non-refundable upon cancellation.';

  Future<Appointment> createPendingBooking({
    required String whatsappPhone,
    required String customerName,
    required String serviceId,
    required DateTime startAtUtc,
    String? designId,
    String? preferredNailShape,
  }) async {
    final service = await _store.findServiceById(serviceId);
    if (service == null || !service.isActive) {
      throw const BookingValidationException('Active service not found.');
    }

    if (designId != null && designId.isNotEmpty) {
      final design = await _store.findDesignById(designId);
      if (design == null || !design.isPublic || design.serviceId != serviceId) {
        throw const BookingValidationException(
          'Selected public design is invalid for this service.',
        );
      }
    }

    final slot = await _engine.validateBookingSlot(
      service: service,
      startAtUtc: startAtUtc,
    );

    final customer = await _store.upsertCustomerByPhone(
      whatsappPhone: whatsappPhone,
      name: customerName,
      preferredNailShape: preferredNailShape,
    );

    final now = _clock().toUtc();
    return _store.insertAppointment(
      Appointment(
        appointmentId: '',
        customerId: customer.customerId,
        serviceId: service.serviceId,
        designId: (designId == null || designId.isEmpty) ? null : designId,
        startAt: slot.startAt,
        endAt: slot.endAt,
        status: AppointmentStatus.pending,
        depositStatus: DepositStatus.unpaid,
        createdAt: now,
      ),
    );
  }

  Future<({Customer? customer, List<Appointment> appointments})> lookupByPhone(
    String whatsappPhone,
  ) async {
    final customer = await _store.findCustomerByPhone(whatsappPhone);
    if (customer == null) {
      return (customer: null, appointments: const <Appointment>[]);
    }
    final list = await _store.listAppointmentsByCustomerId(customer.customerId);
    return (customer: customer, appointments: list);
  }

  Future<CancellationResult> cancelBooking(
    String appointmentId, {
    String? reason,
  }) async {
    final existing = await _store.findAppointmentById(appointmentId);
    if (existing == null) {
      throw const BookingNotFoundException('Appointment not found.');
    }
    if (!existing.status.canMoveTo(AppointmentStatus.cancelled)) {
      throw BookingValidationException(
        'Cannot cancel an appointment that is ${existing.status.label}.',
      );
    }

    final updated = await _store.updateAppointment(
      existing.copyWith(
        status: AppointmentStatus.cancelled,
        cancellationReason: reason ?? 'customer_cancelled',
      ),
    );

    final forfeited = existing.depositStatus == DepositStatus.received
        ? depositAmountRm
        : 0;

    return CancellationResult(
      appointment: updated,
      warning: nonRefundableDepositWarning,
      depositForfeitedRm: forfeited,
    );
  }

  Future<RescheduleEscalationResult> escalateReschedule(
    String appointmentId, {
    String? note,
  }) async {
    final existing = await _store.findAppointmentById(appointmentId);
    if (existing == null) {
      throw const BookingNotFoundException('Appointment not found.');
    }
    if (existing.status == AppointmentStatus.completed ||
        existing.status == AppointmentStatus.cancelled) {
      throw BookingValidationException(
        'Cannot reschedule an appointment that is ${existing.status.label}.',
      );
    }

    final updated = await _store.updateAppointment(
      existing.copyWith(
        rescheduleRequested: true,
        rescheduleNote: note?.trim().isEmpty ?? true ? null : note!.trim(),
      ),
    );

    return RescheduleEscalationResult(
      appointment: updated,
      escalatedToOwner: true,
      message: 'Your reschedule request has been forwarded to the owner for confirmation.',
    );
  }

  Future<Appointment> approveBooking(String appointmentId) async {
    final existing = await _store.findAppointmentById(appointmentId);
    if (existing == null) {
      throw const BookingNotFoundException('Appointment not found.');
    }
    if (!existing.status.canMoveTo(AppointmentStatus.confirmed)) {
      throw BookingValidationException(
        'Cannot approve an appointment that is ${existing.status.label}.',
      );
    }
    return _store.updateAppointment(
      existing.copyWith(
        status: AppointmentStatus.confirmed,
        approvedAt: _clock().toUtc(),
      ),
    );
  }
}
