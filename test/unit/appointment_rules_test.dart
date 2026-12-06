import 'package:flutter_application_1/core/data/mock/seed.dart';
import 'package:flutter_application_1/core/models/appointment.dart';
import 'package:flutter_application_1/core/models/customer.dart';
import 'package:flutter_application_1/core/models/enums.dart';
import 'package:flutter_application_1/core/models/service.dart';
import 'package:flutter_test/flutter_test.dart';

Appointment _appt(
  AppointmentStatus status, {
  DepositStatus deposit = DepositStatus.unpaid,
  String? designId,
}) => Appointment(
  appointmentId: 'apt-test',
  customerId: 'cus-test',
  serviceId: 'svc-test',
  designId: designId,
  startAt: DateTime.utc(2026, 11, 19, 2),
  endAt: DateTime.utc(2026, 11, 19, 4),
  status: status,
  depositStatus: deposit,
);

void main() {
  const pending = AppointmentStatus.pending;
  const confirmed = AppointmentStatus.confirmed;
  const completed = AppointmentStatus.completed;
  const cancelled = AppointmentStatus.cancelled;

  group('BR-01 / BR-02: daily cap of five bookings', () {
    test('the cap is five', () {
      expect(dailyCap, 5);
    });

    test('only Pending and Confirmed hold a slot', () {
      expect(pending.holdsSlot, isTrue);
      expect(confirmed.holdsSlot, isTrue);
      expect(completed.holdsSlot, isFalse);
      expect(cancelled.holdsSlot, isFalse);
    });

    test('free slots drop by one for every held appointment', () {
      for (var held = 0; held <= dailyCap; held++) {
        final day = List.generate(held, (_) => _appt(confirmed));
        expect(freeSlots(day), dailyCap - held, reason: '$held held');
      }
    });

    test('free slots never go below zero', () {
      expect(freeSlots(List.generate(9, (_) => _appt(pending))), 0);
    });

    test('Completed and Cancelled nevcer reduce free slots', () {
      final day = [
        ...List.generate(3, (_) => _appt(completed)),
        ...List.generate(3, (_) => _appt(cancelled)),
      ];
      expect(freeSlots(day), dailyCap);
    });
  });

  group('BR-07: status workflow', () {
    test('Oending can become Confirmed or Cancelled', () {
      expect(pending.canMoveTo(confirmed), isTrue);
      expect(pending.canMoveTo(cancelled), isTrue);
    });

    test('Pending cannot skip straight to Completed', () {
      expect(pending.canMoveTo(completed), isFalse);
      expect(() => _appt(pending).moveTo(completed), throwsStateError);
    });

    test('Confirmed can become Completed or Cancelled but not go back', () {
      expect(confirmed.canMoveTo(completed), isTrue);
      expect(confirmed.canMoveTo(cancelled), isTrue);
      expect(confirmed.canMoveTo(pending), isFalse);
    });

    test('Completed is final', () {
      for (final next in AppointmentStatus.values) {
        expect(completed.canMoveTo(next), isFalse, reason: 'to $next');
      }
    });

    test('Cancelled is final', () {
      for (final next in AppointmentStatus.values) {
        expect(cancelled.canMoveTo(next), isFalse, reason: 'to $next');
      }
    });

    test('a status cannot move itself', () {
      for (final s in AppointmentStatus.values) {
        expect(s.canMoveTo(s), isFalse, reason: '$s');
      }
    });

    test('the error message names both statuses', () {
      expect(
        () => _appt(completed).moveTo(cancelled),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Cannot change Completed to Cancelled.',
          ),
        ),
      );
    });
  });

  group('Appointment.moveTo', () {
    test('keeps ids, times and design', () {
      final before = _appt(pending, designId: 'des-1');
      final after = before.moveTo(confirmed);
      expect(after.appointmentId, before.appointmentId);
      expect(after.customerId, before.customerId);
      expect(after.serviceId, before.serviceId);
      expect(after.designId, 'des-1');
      expect(after.startAt, before.startAt);
      expect(after.endAt, before.endAt);
    });

    test('keeps the deposit status unless a new one is given', () {
      final kept = _appt(pending).moveTo(confirmed);
      expect(kept.depositStatus, DepositStatus.unpaid);
      final changed = _appt(pending)
          .moveTo(confirmed, depositStatus: DepositStatus.received);
      expect(changed.depositStatus, DepositStatus.received);
    });

    test('returns a new object and leaves the original unchanged', () {
      final before = _appt(pending);
      final after = before.moveTo(cancelled);
      expect(before.status, pending);
      expect(identical(before, after), isFalse);
    });
  });

  group('labels shown to the owner', () {
    test('appointment status labels', () {
      expect(AppointmentStatus.values.map((s) => s.label), [
        'Pending',
        'Confirmed',
        'Completed',
        'Cancelled',
      ]);
    });

    test('deposit status labels', () {
      expect(DepositStatus.unpaid.label, 'Deposit unpaid');
      expect(DepositStatus.received.label, 'Deposit received');
    });

    test('Stock level labels', () {
      expect(StockLevel.inStock.label, 'In stock');
      expect(StockLevel.low.label, 'Low stock');
      expect(StockLevel.out.label, 'Out of stock');
    });

    test(
      'every status label is different, so status is never colour alone',
      () {
        final labels = {
          ...AppointmentStatus.values.map((s) => s.label),
          ...DepositStatus.values.map((s) => s.label),
          ...StockLevel.values.map((s) => s.label),
        };
        expect(labels.length, 9);
      },
    );
  });

  group('BR-03: service duration', () {
    test('limits are 120 and 180 minutes', () {
      expect(minDuration, 120);
      expect(maxDuration, 180);
    });

    test('every seeded service lasts 120 to 180 minutes', () {
      for (final s in seedServices()) {
        expect(s.durationMax, inInclusiveRange(minDuration, maxDuration));
      }
    });

    test('Service types are Gel, Extensions and Nail art', () {
      expect(serviceTypes, ['Gel', 'Extensions', 'Nail art']);
    });
  });

  group('Service and Customer models', () {
    const service = Service(
      serviceId: 'svc-x',
      name: 'Gel Manicure',
      serviceType: 'Gel',
      priceRm: 60,
      durationMax: 120,
    );

    test('a new service is active by default', () {
      expect(service.isActive, isTrue);
    });

    test('copyWith changes only the given fields', () {
      final edited = service.copyWith(priceRm: 65, isActive: false);
      expect(edited.priceRm, 65);
      expect(edited.isActive, isFalse);
      expect(edited.serviceId, 'svc-x');
      expect(edited.name, 'Gel Manicure');
      expect(edited.serviceType, 'Gel');
      expect(edited.durationMax, 120);
    });

    test('BR-15: is a price change on a copy does not alter the original', () {
      final edited = service.copyWith(priceRm: 99);
      expect(service.priceRm, 60);
      expect(edited.priceRm, 99);
    });

    test('a customer without a profile has no allergy or shape', () {
      const c = Customer(
        customerId: 'c',
        whatsappPhone: '+60123456789',
        name: 'Test',
      );
      expect(c.profile.allergyAlert, isNull);
      expect(c.profile.preferredNailShape, isNull);
      expect(c.profile.treatmentNotes, isNull);
    });
  });
}
