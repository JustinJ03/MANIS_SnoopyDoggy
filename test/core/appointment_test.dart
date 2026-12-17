import 'package:flutter_application_1/repositories/mock/seed.dart';
import 'package:flutter_application_1/models/appointment.dart';
import 'package:flutter_application_1/models/enums.dart';
import 'package:flutter_application_1/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

Appointment appt(AppointmentStatus s) => Appointment(
  appointmentId: 'a',
  customerId: 'c',
  serviceId: 's',
  startAt: DateTime.utc(2026, 11, 19, 2),
  endAt: DateTime.utc(2026, 11, 19, 4),
  status: s,
  depositStatus: DepositStatus.unpaid,
);

void main() {
  const p = AppointmentStatus.pending, c = AppointmentStatus.confirmed;
  const done = AppointmentStatus.completed, x = AppointmentStatus.cancelled;
  const cr = AppointmentStatus.cancellationRequested;
  const rr = AppointmentStatus.rescheduleRequested;

  test('BR-07: only the allowed status changes', () {
    final allowed = {
      (p, c),
      (p, x),
      (c, done),
      (c, x),
      (c, cr),
      (c, rr),
      (cr, x),
      (cr, c),
      (rr, x),
      (rr, c),
    };
    for (final from in AppointmentStatus.values) {
      for (final to in AppointmentStatus.values) {
        expect(
          from.canMoveTo(to),
          allowed.contains((from, to)),
          reason: '$from → $to',
        );
      }
    }
    expect(() => appt(done).moveTo(x), throwsStateError);
    final confirmed = appt(p).moveTo(c, depositStatus: DepositStatus.received);
    expect(confirmed.status, c);
    expect(confirmed.depositStatus, DepositStatus.received);
  });

  test('a reschedule request moves to the requested time when confirmed', () {
    final from = DateTime.utc(2026, 11, 22, 2),
        to = DateTime.utc(2026, 11, 23, 10);
    final request = Appointment(
      appointmentId: 'a',
      customerId: 'c',
      serviceId: 's',
      startAt: from,
      endAt: from.add(const Duration(hours: 2)),
      status: rr,
      depositStatus: DepositStatus.received,
      requestedStartAt: to,
      requestedEndAt: to.add(const Duration(hours: 2)),
    );
    final moved = request.rescheduled();
    expect(
      (moved.status, moved.startAt, moved.requestedStartAt),
      (c, to, null),
    );
    final kept = request.moveTo(c);
    expect((kept.startAt, kept.requestedStartAt), (from, null));
    expect(() => appt(c).rescheduled(), throwsStateError);
  });

  test('BR-02: Pending and Confirmed count toward the 5-per-day cap', () {
    expect(freeSlots([]), 5);
    expect(freeSlots([appt(p), appt(c), appt(x), appt(done)]), 3);
    expect(freeSlots(List.filled(6, appt(c))), 0);
  });

  test('formatters show MYT and RM', () {
    final start = DateTime.utc(2026, 11, 19, 2); // 10:00 MYT
    expect(
      formatTimeRange(start, start.add(const Duration(hours: 2))),
      '10:00 AM – 12:00 PM',
    );
    expect(formatTime(DateTime.utc(2026, 11, 19, 16)), '12:00 AM');
    expect(formatRm(60), 'RM 60.00');
    expect(
      todayMyt(DateTime.utc(2026, 11, 19, 17)),
      DateTime.utc(2026, 11, 20),
    );
    expect(formatDate(DateTime.utc(2026, 11, 19)), 'Thu, 19 Nov 2026');
  });

  test('seeded schedule is stored in UTC and lands on today in MYT', () {
    final now = DateTime.utc(2026, 11, 19, 1);
    final today = seedAppointments(now)
        .where((a) => isSameMytDay(a.startAt, todayMyt(now)));
    expect(today.length, 3);
    expect(today.every((a) => a.startAt.isUtc), isTrue);
  });

  test('confirming marks the deposit received by default', () {
    expect(
      appt(AppointmentStatus.pending)
          .moveTo(AppointmentStatus.confirmed)
          .depositStatus,
      DepositStatus.received,
    );
  });

  test('appointment_status values parse case-insensitively', () {
    expect(AppointmentStatus.parse('Confirmed'), AppointmentStatus.confirmed);
    expect(AppointmentStatus.parse('completed'), AppointmentStatus.completed);
    expect(AppointmentStatus.parse('Cancelled'), AppointmentStatus.cancelled);
    expect(AppointmentStatus.parse(null), AppointmentStatus.pending);
    for (final raw in [
      'Cancellation Requested',
      'cancel_requested',
      'Pending Cancellation',
    ]) {
      expect(AppointmentStatus.parse(raw), cr, reason: raw);
    }
  });

  test('deposit status derives from deposit_proofs.status', () {
    expect(DepositStatus.fromProofStatus(null), DepositStatus.unpaid);
    expect(DepositStatus.fromProofStatus('rejected'), DepositStatus.unpaid);
    expect(
      DepositStatus.fromProofStatus('pending'),
      DepositStatus.proofUploaded,
    );
    expect(DepositStatus.fromProofStatus('Approved'), DepositStatus.received);
  });
}
