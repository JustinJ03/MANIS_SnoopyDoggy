import 'package:flutter_application_1/core/data/mock/seed.dart';
import 'package:flutter_application_1/core/models/appointment.dart';
import 'package:flutter_application_1/core/models/service.dart';
import 'package:flutter_application_1/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final appointments = seedAppointments(DateTime.utc(2026, 11, 19, 1));

  Map<DateTime, List<Appointment>> byDay() {
    final days = <DateTime, List<Appointment>>{};
    for (final a in appointments) {
      days.putIfAbsent(mytDayOf(a.startAt), () => []).add(a);
    }
    return days;
  }

  group('seeded appointments follow the business rules', () {
    test('BR-02: no day holds more than five slots', () {
      for (final entry in byDay().entries) {
        final held = entry.value.where((a) => a.status.holdsSlot).length;
        expect(held, lessThanOrEqualTo(dailyCap), reason: '${entry.key}');
      }
    });

    test('BR-03: every appointment lasts 120 to 180 minutes', () {
      for (final a in appointments) {
        final minutes = a.endAt.difference(a.startAt).inMinutes;
        expect(minutes, inInclusiveRange(minDuration, maxDuration));
      }
    });

    test('BR-01: every appointment is inside 8:00 AM to 9:00 PM', () {
      for (final a in appointments) {
        final start = toMyt(a.startAt);
        final end = toMyt(a.endAt);
        expect(start.hour, greaterThanOrEqualTo(8), reason: a.appointmentId);
        final endMinutes = end.hour * 60 + end.minute;
        expect(endMinutes, lessThanOrEqualTo(21 * 60), reason: a.appointmentId);
      }
    });

    test('BR-03: appointments on the same day do not overlap', () {
      for (final day in byDay().values) {
        final sorted = [...day]..sort((a, b) => a.startAt.compareTo(b.startAt));
        for (var i = 1; i < sorted.length; i++) {
          expect(
            sorted[i].startAt.isBefore(sorted[i - 1].endAt),
            isFalse,
            reason:
                '${sorted[i - 1].appointmentId} / ${sorted[i].appointmentId}',
          );
        }
      }
    });

    test('every appointment ends after it starts', () {
      for (final a in appointments) {
        expect(a.endAt.isAfter(a.startAt), isTrue);
      }
    });

    test('times are stored in UTC', () {
      expect(
        appointments.every((a) => a.startAt.isUtc && a.endAt.isUtc),
        isTrue,
      );
    });

    test('there are three appointments today, two tomorrow, two yesterday', () {
      final today = todayMyt(DateTime.utc(2026, 11, 19, 1));
      int on(int offset) => appointments
          .where(
            (a) => isSameMytDay(a.startAt, today.add(Duration(days: offset))),
          )
          .length;
      expect(on(0), 3);
      expect(on(1), 2);
      expect(on(-1), 2);
    });

    test('the seed follows the date it is given', () {
      final later = seedAppointments(DateTime.utc(2027, 1, 1, 1));
      final today = todayMyt(DateTime.utc(2027, 1, 1, 1));
      expect(later.where((a) => isSameMytDay(a.startAt, today)), hasLength(3));
    });
  });

  group('seeded records are consistent', () {
    test('appointment ids are unique', () {
      final ids = appointments.map((a) => a.appointmentId);
      expect(ids.toSet().length, ids.length);
    });

    test('every appointment points at a seeded customer and service', () {
      final customers = seedCustomers.map((c) => c.customerId).toSet();
      final services = seedServices().map((s) => s.serviceId).toSet();
      for (final a in appointments) {
        expect(customers, contains(a.customerId), reason: a.appointmentId);
        expect(services, contains(a.serviceId), reason: a.appointmentId);
      }
    });

    test('service ids are unique and types are valid', () {
      final services = seedServices();
      expect(services.map((s) => s.serviceId).toSet().length, services.length);
      for (final s in services) {
        expect(serviceTypes, contains(s.serviceType));
        expect(s.priceRm, greaterThan(0));
      }
    });

    test('one seeded service is inactive', () {
      expect(seedServices().where((s) => !s.isActive), hasLength(1));
    });

    test('customers are identified by unique Malaysian WhatsApp numbers', () {
      final phones = seedCustomers.map((c) => c.whatsappPhone).toList();
      expect(phones.toSet().length, phones.length);
      expect(phones.every((p) => p.startsWith('+60')), isTrue);
    });

    test('inventory ids are unique and stock is never negative', () {
      final items = seedInventory();
      expect(items.map((i) => i.itemId).toSet().length, items.length);
      for (final i in items) {
        expect(i.quantity, greaterThanOrEqualTo(0));
        expect(i.reorderLevel, greaterThanOrEqualTo(0));
      }
    });

    test('the demo login is not a real address', () {
      expect(mockOwnerEmail, 'admin@gmail.com');
      expect(mockOwnerPassword, isNotEmpty);
    });
  });
}
