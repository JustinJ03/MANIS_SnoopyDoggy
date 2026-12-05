import 'models.dart';
import 'store.dart';

/// Auto-cancels Confirmed bookings left unpaid >= 24 hours after owner approval.
class AppointmentExpiryService {
  AppointmentExpiryService(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final BookingStore _store;
  final DateTime Function() _clock;

  static const Duration unpaidGracePeriod = Duration(hours: 24);

  Future<List<Appointment>> expireUnpaidBookings() async {
    final now = _clock().toUtc();
    final all = await _store.listAppointments();
    final expired = <Appointment>[];

    for (final apt in all) {
      if (apt.status == AppointmentStatus.confirmed &&
          apt.depositStatus == DepositStatus.unpaid &&
          apt.approvedAt != null &&
          now.difference(apt.approvedAt!.toUtc()) >= unpaidGracePeriod) {
        final cancelled = apt.copyWith(
          status: AppointmentStatus.cancelled,
          cancellationReason: 'auto_cancelled_unpaid_24h',
        );
        await _store.updateAppointment(cancelled);
        expired.add(cancelled);
      }
    }

    return expired;
  }
}
