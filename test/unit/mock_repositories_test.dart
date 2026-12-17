import 'package:flutter_application_1/repositories/mock/mock_repositories.dart';
import 'package:flutter_application_1/repositories/mock/seed.dart';
import 'package:flutter_application_1/repositories/repositories.dart';
import 'package:flutter_application_1/models/appointment.dart';
import 'package:flutter_application_1/models/customer.dart';
import 'package:flutter_application_1/models/enums.dart';
import 'package:flutter_application_1/models/inventory_item.dart';
import 'package:flutter_application_1/models/service.dart';
import 'package:flutter_application_1/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

Appointment _at(String id, DateTime startUtc, AppointmentStatus status) =>
    Appointment(
      appointmentId: id,
      customerId: 'cus-1',
      serviceId: 'svc-1',
      startAt: startUtc,
      endAt: startUtc.add(const Duration(hours: 2)),
      status: status,
      depositStatus: DepositStatus.unpaid,
    );

void main() {
  setUp(() {
    mockLatency = Duration.zero;
  });

  group('AppointmentRepository (FR-09, FR-10, BR-07)', () {
    test('forDay returns only that Malaysia day, three today', () async {
      final repo = MockAppointmentRepository();
      expect((await repo.forDay(todayMyt())).length, 3);
    });

    test('forDay returns tomorrow\'s two requests', () async {
      final repo = MockAppointmentRepository();
      final tomorrow = todayMyt().add(const Duration(days: 1));
      expect((await repo.forDay(tomorrow)).length, 2);
    });

    test('forDay is empty for a day with no bookings', () async {
      final repo = MockAppointmentRepository();
      final later = todayMyt().add(const Duration(days: 30));
      expect(await repo.forDay(later), isEmpty);
    });

    test('a booking at 00:30 MYT belongs to the new Malaysia day', () async {
      final repo = MockAppointmentRepository([
        _at(
          'late',
          DateTime.utc(2026, 11, 19, 16, 30),
          AppointmentStatus.pending,
        ),
      ]);
      expect(await repo.forDay(DateTime.utc(2026, 11, 19)), isEmpty);
      expect(await repo.forDay(DateTime.utc(2026, 11, 20)), hasLength(1));
    });

    test('pending returns only Pending requests', () async {
      final repo = MockAppointmentRepository();
      final pending = await repo.pending();
      expect(pending, hasLength(5));
      expect(
        pending.every((a) => a.status == AppointmentStatus.pending),
        isFalse,
      );
    });

    test('hasBookings is true for a booked service, false otherwise', () async {
      final repo = MockAppointmentRepository();
      expect(await repo.hasBookings('svc-1'), isTrue);
      expect(await repo.hasBookings('svc-6'), isFalse);
      expect(await repo.hasBookings('svc-missing'), isFalse);
    });

    test('FR-10: confirming a request records the deposit', () async {
      final repo = MockAppointmentRepository();
      final updated = await repo.changeStatus(
        'apt-2',
        AppointmentStatus.confirmed,
      );
      expect(updated.status, AppointmentStatus.confirmed);
      expect(updated.depositStatus, DepositStatus.received);
      expect(await repo.pending(), hasLength(4));
    });

    test('confirming a reschedule moves the booking', () async {
      final repo = MockAppointmentRepository();
      final moved = await repo.approveReschedule('apt-9');
      expect(moved.status, AppointmentStatus.confirmed);
      expect(moved.requestedStartAt, isNull);
      expect(repo.approveReschedule('apt-1'), throwsStateError);
    });

    test('rejecting a request cancels it and frees the slot', () async {
      final repo = MockAppointmentRepository();
      final today = todayMyt();
      expect(freeSlots(await repo.forDay(today)), 2);
      await repo.changeStatus('apt-2', AppointmentStatus.cancelled);
      expect(freeSlots(await repo.forDay(today)), 3);
    });

    test('BR-07: a cancelled booking cannot be confirmed', () async {
      final repo = MockAppointmentRepository();
      expect(
        repo.changeStatus('apt-7', AppointmentStatus.confirmed),
        throwsStateError,
      );
    });

    test('BR-07: a completed booking cannot be cancelled', () async {
      final repo = MockAppointmentRepository();
      expect(
        repo.changeStatus('apt-6', AppointmentStatus.cancelled),
        throwsStateError,
      );
    });

    test('changing an unknown appointment throws', () async {
      final repo = MockAppointmentRepository();
      expect(
        repo.changeStatus('apt-missing', AppointmentStatus.confirmed),
        throwsStateError,
      );
    });

    test('a refused change leaves the appointment as it was', () async {
      final repo = MockAppointmentRepository();
      await expectLater(
        repo.changeStatus('apt-7', AppointmentStatus.confirmed),
        throwsStateError,
      );
      final yesterday = todayMyt().subtract(const Duration(days: 1));
      final day = await repo.forDay(yesterday);
      final apt7 = day.firstWhere((a) => a.appointmentId == 'apt-7');
      expect(apt7.status, AppointmentStatus.cancelled);
    });
  });

  group('CustomerRepository (FR-11)', () {
    test('byIds with no ids returns an empty list', () async {
      expect(await MockCustomerRepository().byIds({}), isEmpty);
    });

    test('byIds returns only the requested customers', () async {
      final found = await MockCustomerRepository().byIds({'cus-1', 'cus-3'});
      expect(found.map((c) => c.name).toSet(), {'Aina Sofea', 'Nurul Izzah'});
    });

    test('byIds ignores ids that do not exist', () async {
      final found = await MockCustomerRepository().byIds({'cus-1', 'cus-404'});
      expect(found, hasLength(1));
    });

    test('allergy alert and nail shape come with the customer', () async {
      final found = await MockCustomerRepository().byIds({'cus-1'});
      expect(found.single.profile.allergyAlert, 'Acetone');
      expect(found.single.profile.preferredNailShape, 'Almond');
    });

    test('customers are identified by WhatsApp number', () async {
      final found = await MockCustomerRepository().byIds({'cus-2'});
      expect(found.single.whatsappPhone, '+60123456702');
    });

    test('save updates customer name, phone, and profile fields', () async {
      final repo = MockCustomerRepository();
      final [before] = await repo.byIds({'cus-5'});
      await repo.save(
        Customer(
          customerId: before.customerId,
          name: '  Sarah Lim-Tan  ',
          whatsappPhone: ' +60129998888 ',
          profile: const CustomerProfile(
            preferredNailShape: 'Almond',
            allergyAlert: 'Latex',
            treatmentNotes: 'Prefers sheer pink.',
          ),
        ),
      );
      final [after] = await repo.byIds({'cus-5'});
      expect(after.name, 'Sarah Lim-Tan');
      expect(after.whatsappPhone, '+60129998888');
      expect(after.profile.preferredNailShape, 'Almond');
      expect(after.profile.allergyAlert, 'Latex');
      expect(after.profile.treatmentNotes, 'Prefers sheer pink.');
    });

    test('save rejects a blank customer name', () async {
      final repo = MockCustomerRepository();
      expect(
        repo.save(
          const Customer(
            customerId: 'cus-5',
            name: '   ',
            whatsappPhone: '+60123456705',
          ),
        ),
        throwsArgumentError,
      );
    });

    test('delete removes the customer and throws when unknown', () async {
      final repo = MockCustomerRepository();
      await repo.delete('cus-5');
      expect(await repo.byIds({'cus-5'}), isEmpty);
      expect(await repo.all(), hasLength(4));
      expect(repo.delete('cus-404'), throwsStateError);
    });
  });

  group('ServiceRepository (FR-05, FR-06, BR-15)', () {
    ServiceRepository newRepo() =>
        MockServiceRepository(MockAppointmentRepository());

    test('all returns the six needed services', () async {
      expect(await newRepo().all(), hasLength(6));
    });

    test('adding a service gives it an id and lists it', () async {
      final repo = newRepo();
      final added = await repo.save(
        const Service(
          serviceId: '',
          name: 'Chrome Powder',
          serviceType: 'Nail art',
          priceRm: 80,
          durationMax: 150,
        ),
      );
      expect(added.serviceId, isNotEmpty);
      expect(await repo.all(), hasLength(7));
    });

    test('two added services get different ids', () async {
      final repo = newRepo();
      const draft = Service(
        serviceId: '',
        name: 'A',
        serviceType: 'Gel',
        priceRm: 50,
        durationMax: 120,
      );
      final a = await repo.save(draft);
      final b = await repo.save(draft);
      expect(a.serviceId, isNot(b.serviceId));
    });

    test('editing a service keeps one copy with the new price', () async {
      final repo = newRepo();
      final all = await repo.all();
      final gel = all.firstWhere((s) => s.serviceId == 'svc-1');
      await repo.save(gel.copyWith(priceRm: 65));
      final after = await repo.all();
      expect(after, hasLength(6));
      expect(after.firstWhere((s) => s.serviceId == 'svc-1').priceRm, 65);
    });

    test('editing an unknown service throws', () async {
      const ghost = Service(
        serviceId: 'svc-404',
        name: 'Ghost',
        serviceType: 'Gel',
        priceRm: 10,
        durationMax: 120,
      );
      expect(newRepo().save(ghost), throwsStateError);
    });

    test('BR-15: a booked service is deactivated, not deleted', () async {
      final repo = newRepo();
      final deleted = await repo.delete('svc-1');
      expect(deleted, isFalse);
      final after = await repo.all();
      expect(after, hasLength(6));
      expect(after.firstWhere((s) => s.serviceId == 'svc-1').isActive, isFalse);
    });

    test('an unbooked service is really deleted', () async {
      final repo = newRepo();
      final deleted = await repo.delete('svc-6');
      expect(deleted, isTrue);
      expect((await repo.all()).any((s) => s.serviceId == 'svc-6'), isFalse);
    });

    test('deleting an unknown service throws', () async {
      expect(newRepo().delete('svc-404'), throwsStateError);
    });
  });

  group('InventoryRepository (FR-07, BR-13)', () {
    const item = InventoryItem(
      itemId: 'inv-1',
      name: 'Gel polish - Blush Pink',
      unit: 'bottle',
      quantity: 4,
      reorderLevel: 2,
    );

    test('all returns the six seeded items', () async {
      expect(await MockInventoryRepository().all(), hasLength(6));
    });

    test('updating the quantity is saved', () async {
      final repo = MockInventoryRepository();
      await repo.save(item.copyWith(quantity: 9));
      final after = await repo.all();
      expect(after.firstWhere((i) => i.itemId == 'inv-1').quantity, 9);
    });

    test('quantity 0 and reorder level 0 are allowed', () async {
      final repo = MockInventoryRepository();
      final saved = await repo.save(
        item.copyWith(quantity: 0, reorderLevel: 0),
      );
      expect(saved.reorderLevel, 0);
    });

    test('AC-07.3: negative quantity is refused', () async {
      expect(
        MockInventoryRepository().save(item.copyWith(quantity: -1)),
        throwsArgumentError,
      );
    });

    test('AC-07.3: negative reorder level is refused', () async {
      expect(
        MockInventoryRepository().save(item.copyWith(reorderLevel: -1)),
        throwsArgumentError,
      );
    });

    test('a new item gets an id and trimmed text', () async {
      final repo = MockInventoryRepository();
      final added = await repo.save(
        const InventoryItem(
          itemId: '',
          name: '  Cuticle oil  ',
          unit: ' bottle ',
          quantity: 3,
          reorderLevel: 1,
        ),
      );
      expect(added.itemId, isNotEmpty);
      expect(added.name, 'Cuticle oil');
      expect(added.unit, 'bottle');
      expect(await repo.all(), hasLength(7));
    });

    test('a new item needs a name', () async {
      expect(
        MockInventoryRepository().save(
          const InventoryItem(
            itemId: '',
            name: '   ',
            unit: 'bottle',
            quantity: 1,
            reorderLevel: 1,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('a new item needs a unit', () async {
      expect(
        MockInventoryRepository().save(
          const InventoryItem(
            itemId: '',
            name: 'Cuticle oil',
            unit: '',
            quantity: 1,
            reorderLevel: 1,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('updating an unknown item throws', () async {
      expect(
        MockInventoryRepository().save(
          const InventoryItem(
            itemId: 'inv-404',
            name: 'Ghost',
            unit: 'bottle',
            quantity: 1,
            reorderLevel: 1,
          ),
        ),
        throwsStateError,
      );
    });

    test('deleting an item removes it from the list', () async {
      final repo = MockInventoryRepository();
      await repo.delete('inv-1');
      final after = await repo.all();
      expect(after, hasLength(5));
      expect(after.any((i) => i.itemId == 'inv-1'), isFalse);
    });

    test('deleting an unknown item throws', () async {
      expect(MockInventoryRepository().delete('inv-404'), throwsStateError);
    });
  });

  group('AuthRepository (FR-02, BR-14)', () {
    test('the right email and password sign the owner in', () async {
      final repo = MockAuthRepository();
      expect(repo.isSignedIn, isFalse);
      await repo.signIn(mockOwnerEmail, mockOwnerPassword);
      expect(repo.isSignedIn, isTrue);
    });

    test('the email is not case sensitive', () async {
      final repo = MockAuthRepository();
      await repo.signIn(mockOwnerEmail, mockOwnerPassword);
      expect(repo.isSignedIn, isTrue);
    });

    test('a wrong password is refused', () async {
      final repo = MockAuthRepository();
      await expectLater(
        repo.signIn(mockOwnerEmail, 'nope'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.kind,
            'kind',
            AuthFailureKind.invalidCredentials,
          ),
        ),
      );
      expect(repo.isSignedIn, isFalse);
    });

    test('an unknown email is refused', () async {
      final repo = MockAuthRepository();
      expect(
        repo.signIn('customer@example.com', mockOwnerPassword),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('the password is case sensitive', () async {
      final repo = MockAuthRepository();
      expect(
        repo.signIn(mockOwnerEmail, mockOwnerPassword.toUpperCase()),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('signOut ends the session', () async {
      final repo = MockAuthRepository(signedIn: true);
      expect(repo.isSignedIn, isTrue);
      await repo.signOut();
      expect(repo.isSignedIn, isFalse);
    });
  });
}
