import 'package:flutter_application_1/repositories/mock/mock_repositories.dart';
import 'package:flutter_application_1/repositories/mock/seed.dart';
import 'package:flutter_application_1/repositories/repositories.dart';
import 'package:flutter_application_1/providers/data_providers.dart';
import 'package:flutter_application_1/models/enums.dart';
import 'package:flutter_application_1/core/utils/formatters.dart';
import 'package:flutter_application_1/providers/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderContainer _container({bool signedIn = false}) {
  final c = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(
        MockAuthRepository(signedIn: signedIn),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  setUp(() {
    mockLatency = Duration.zero;
  });

  group('AuthController (FR-02)', () {
    test('starts signed out', () {
      expect(_container().read(authControllerProvider), isFalse);
    });

    test('starts signed in when the repository already has s session', () {
      expect(_container(signedIn: true).read(authControllerProvider), isTrue);
    });

    test('a correct sign-in switches the state to signed in', () async {
      final c = _container();
      await c
          .read(authControllerProvider.notifier)
          .signIn(mockOwnerEmail, mockOwnerPassword);
      expect(c.read(authControllerProvider), isTrue);
    });

    test('a wrong password throws and stays signed out', () async {
      final c = _container();
      await expectLater(
        c.read(authControllerProvider.notifier).signIn(mockOwnerEmail, 'bad'),
        throwsA(isA<AuthFailure>()),
      );
      expect(c.read(authControllerProvider), isFalse);
    });

    test('signOut switches the state back', () async {
      final c = _container(signedIn: true);
      await c.read(authControllerProvider.notifier).signOut();
      expect(c.read(authControllerProvider), isFalse);
    });
  });
  group('booking providers (FR-09, FR-10)', () {
    test('today\'s bookings come back in start-time order', () async {
      final c = _container();
      final list = await c.read(dayBookingsProvider(todayMyt()).future);
      expect(list.map((b) => b.customer.name), [
        'Aina Sofea',
        'Tan Mei Ling',
        'Nurul Izzah',
      ]);
    });

    test('each booking is joined with its service', () async {
      final c = _container();
      final list = await c.read(dayBookingsProvider(todayMyt()).future);
      final tan = list.firstWhere((b) => b.customer.name == 'Tan Mei Ling');
      expect(tan.service.name, 'Custom Nail Art');
      expect(tan.appointment.status, AppointmentStatus.pending);
    });

    test('pending bookings are the three requests, soonest first', () async {
      final c = _container();
      final list = await c.read(pendingBookingsProvider.future);
      expect(list, hasLength(4));
      final starts = list.map((b) => b.appointment.startAt).toList();
      expect(starts, orderedEquals([...starts]..sort()));
    });

    test('a day with no bookings gives an empty list', () async {
      final c = _container();
      final later = todayMyt().add(const Duration(days: 30));
      expect(await c.read(dayBookingsProvider(later).future), isEmpty);
    });

    test('servicesProvider loads all six services', () async {
      expect(await _container().read(servicesProvider.future), hasLength(6));
    });

    test('inventoryProvider loads all six items', () async {
      expect(await _container().read(inventoryProvider.future), hasLength(6));
    });
  });

  group('online state (NFR-04)', () {
    test('the app starts online', () {
      expect(_container().read(onlineProvider), isTrue);
    });

    test('set(false) marks the app offline and set(true) restores it', () {
      final c = _container();
      c.read(onlineProvider.notifier).set(false);
      expect(c.read(onlineProvider), isFalse);
      c.read(onlineProvider.notifier).set(true);
      expect(c.read(onlineProvider), isTrue);
    });
  });
}
