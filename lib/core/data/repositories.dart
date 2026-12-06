import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/appointment.dart';
import '../models/customer.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/sale.dart';
import '../models/service.dart';
import '../utils/formatters.dart';
import 'mock/mock_repositories.dart';

enum AuthFailureKind { invalidCredentials, connection }

class AuthFailure implements Exception {
  const AuthFailure(this.kind);
  final AuthFailureKind kind;
}

abstract interface class AuthRepository {
  bool get isSignedIn;

  /// Throws [AuthFailure].
  Future<void> signIn(String email, String password);
  Future<void> signOut();
}

/// Queries are scoped to what a screen shows: never "every appointment ever",
/// which grows by ~1,800 rows a year at five bookings a day.
abstract interface class AppointmentRepository {
  /// Appointments starting on one Malaysia-time day (UI-02),
  /// e.g. `GET /appointments?date=2026-11-19`.
  Future<List<Appointment>> forDay(DateTime mytDay);

  /// Pending requests (UI-03 and the tab badge),
  /// e.g. `GET /appointments?status=pending`.
  Future<List<Appointment>> pending();

  /// One customer's appointments (UI-06 visit history),
  /// e.g. `GET /appointments?customer_id=cus-1`.
  Future<List<Appointment>> forCustomer(String customerId);

  /// One appointment (UI-04). Throws [StateError] when it does not exist.
  Future<Appointment> byId(String appointmentId);

  /// Whether any appointment uses the service (BR-15).
  Future<bool> hasBookings(String serviceId);

  /// Applies BR-07 via [Appointment.moveTo]; throws [StateError] if not allowed.
  Future<Appointment> changeStatus(
    String appointmentId,
    AppointmentStatus next, {
    DepositStatus? depositStatus,
  });
}

abstract interface class CustomerRepository {
  /// Only the customers a screen shows, e.g. `GET /customers?ids=a,b`.
  /// Fetching by id (not caching the full list) also picks up customers the
  /// WhatsApp bot created since the last load.
  Future<List<Customer>> byIds(Set<String> customerIds);

  /// Every customer, for UI-06 instant search (NFR-01). A one-owner salon has
  /// hundreds of customers, so filtering on the device beats a query per key.
  Future<List<Customer>> all();
}

abstract interface class DesignRepository {
  Future<List<Design>> byIds(Set<String> designIds);
}

abstract interface class ServiceRepository {
  Future<List<Service>> all();

  /// Adds when [Service.serviceId] is empty, otherwise updates.
  Future<Service> save(Service service);

  /// BR-15: returns false when the service has bookings and was only
  /// deactivated instead of deleted.
  Future<bool> delete(String serviceId);
}

abstract interface class InventoryRepository {
  Future<List<InventoryItem>> all();

  /// Adds the item when [InventoryItem.itemId] is empty, else updates it.
  /// Throws [ArgumentError] for negative quantity or reorder level (AC-07.3),
  /// or a new item without a name or unit.
  Future<InventoryItem> save(InventoryItem item);

  /// FR-07: subtracts the service's [ServiceItemUsage], never below 0.
  Future<void> deductUsage(String serviceId);
}

abstract interface class SaleRepository {
  /// Sales sold in one MYT month (UI-08). [mytMonth] is any day in it.
  Future<List<Sale>> forMonth(DateTime mytMonth);

  /// Records a sale (FR-12); a blank saleId gets a new id.
  Future<Sale> add(Sale sale);
}

// shortcut: mock repositories with seeded by.cashlyn data; override with API
// repositories once backend #7 is ready.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => MockAuthRepository(),
);
final appointmentRepositoryProvider = Provider<AppointmentRepository>(
  (ref) => MockAppointmentRepository(),
);
final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => MockCustomerRepository(),
);
final serviceRepositoryProvider = Provider<ServiceRepository>(
  (ref) => MockServiceRepository(ref.watch(appointmentRepositoryProvider)),
);
final inventoryRepositoryProvider = Provider<InventoryRepository>(
  (ref) => MockInventoryRepository(),
);
final designRepositoryProvider = Provider<DesignRepository>(
  (ref) => MockDesignRepository(),
);
// shortcut: no sales/usage tables on Supabase yet, so sales stay in memory
// even when appointments are live; add Supabase repos when the tables land.
final saleRepositoryProvider = Provider<SaleRepository>(
  (ref) => MockSaleRepository(),
);

/// An appointment joined with its customer and service, for UI-02 and UI-03.
class Booking {
  const Booking(this.appointment, this.customer, this.service);
  final Appointment appointment;
  final Customer customer;
  final Service service;
}

/// One MYT day's bookings in startAt order (UI-02). Key: `mytDayOf(...)`.
final dayBookingsProvider = FutureProvider.family<List<Booking>, DateTime>(
  (ref, mytDay) =>
      _bookings(ref, ref.watch(appointmentRepositoryProvider).forDay(mytDay)),
);

/// Pending requests in startAt order (UI-03, tab badge).
final pendingBookingsProvider = FutureProvider<List<Booking>>(
  (ref) => _bookings(ref, ref.watch(appointmentRepositoryProvider).pending()),
);

/// One appointment with its customer and service (UI-04).
final bookingProvider = FutureProvider.family<Booking, String>(
  (ref, appointmentId) async => (await _bookings(
    ref,
    ref
        .watch(appointmentRepositoryProvider)
        .byId(appointmentId)
        .then((a) => [a]),
  )).single,
);

/// After an appointment changes: refresh every list that shows it.
void invalidateBookings(WidgetRef ref, Appointment changed) => ref
  ..invalidate(pendingBookingsProvider)
  ..invalidate(dayBookingsProvider(mytDayOf(changed.startAt)))
  ..invalidate(bookingProvider(changed.appointmentId))
  ..invalidate(customerBookingsProvider(changed.customerId));

/// BR-12 Mark Completed: status to Completed (BR-07), a [Sale] under the
/// service type (FR-12) and stock deducted (FR-07). Visit history (FR-11) is
/// the customer's completed appointments, so it follows the status.
/// Throws [StateError] when the appointment is not Confirmed any more.
// shortcut: three calls, not one transaction; move into one backend RPC
// when the sales and usage tables exist.
Future<Sale> completeBooking(WidgetRef ref, Booking b) async {
  final done = await ref
      .read(appointmentRepositoryProvider)
      .changeStatus(b.appointment.appointmentId, AppointmentStatus.completed);
  final sale = await ref
      .read(saleRepositoryProvider)
      .add(
        Sale(
          saleId: '',
          appointmentId: done.appointmentId,
          serviceType: b.service.serviceType,
          amountRm: b.service.priceRm,
          soldAt: DateTime.now().toUtc(),
        ),
      );
  await ref.read(inventoryRepositoryProvider).deductUsage(b.service.serviceId);
  invalidateBookings(ref, done);
  ref
    ..invalidate(inventoryProvider)
    ..invalidate(monthSalesProvider);
  return sale;
}

/// One MYT month's sales (UI-08). Key: the 1st of the month, `DateTime.utc`.
final monthSalesProvider = FutureProvider.family<List<Sale>, DateTime>(
  (ref, mytMonth) => ref.watch(saleRepositoryProvider).forMonth(mytMonth),
);

/// Joins appointments with their customers (fetched by id) and the cached
/// service list. All watches happen before the first await.
Future<List<Booking>> _bookings(
  Ref ref,
  Future<List<Appointment>> query,
) async {
  final customerRepo = ref.watch(customerRepositoryProvider);
  final servicesFuture = ref.watch(servicesProvider.future);
  final appointments = await query;
  final (customers, services) = await (
    customerRepo.byIds({for (final a in appointments) a.customerId}),
    servicesFuture,
  ).wait;
  final c = {for (final x in customers) x.customerId: x};
  final s = {for (final x in services) x.serviceId: x};
  final sorted = [...appointments]
    ..sort((a, b) => a.startAt.compareTo(b.startAt));
  // A dangling id (record removed on the backend) degrades one card instead
  // of failing the whole schedule.
  return [
    for (final a in sorted)
      Booking(
        a,
        c[a.customerId] ??
            Customer(
              customerId: a.customerId,
              whatsappPhone: '',
              name: 'Unknown customer',
            ),
        s[a.serviceId] ??
            Service(
              serviceId: a.serviceId,
              name: 'Unknown service',
              serviceType: '',
              priceRm: 0,
              durationMax: a.endAt.difference(a.startAt).inMinutes,
              isActive: false,
            ),
      ),
  ];
}

/// All customers by name (UI-06).
final customersProvider = FutureProvider<List<Customer>>((ref) async {
  final list = await ref.watch(customerRepositoryProvider).all();
  return [...list]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});

/// One customer's bookings, oldest first (UI-06 visit history).
final customerBookingsProvider = FutureProvider.family<List<Booking>, String>(
  (ref, customerId) => _bookings(
    ref,
    ref.watch(appointmentRepositoryProvider).forCustomer(customerId),
  ),
);

/// Design photos from one customer's bookings (UI-06).
final customerDesignsProvider = FutureProvider.family<List<Design>, String>((
  ref,
  customerId,
) async {
  final repo = ref.watch(designRepositoryProvider);
  final bookings = await ref.watch(customerBookingsProvider(customerId).future);
  return repo.byIds({for (final b in bookings) ?b.appointment.designId});
});

final servicesProvider = FutureProvider<List<Service>>(
  (ref) => ref.watch(serviceRepositoryProvider).all(),
);

final inventoryProvider = FutureProvider<List<InventoryItem>>(
  (ref) => ref.watch(inventoryRepositoryProvider).all(),
);

class Online extends Notifier<bool> {
  @override
  bool build() => true;
  void set(bool value) => state = value;
}

// shortcut: nothing sets this to false yet; wire connectivity_plus when the
// real API repositories land (M3).
final onlineProvider = NotifierProvider<Online, bool>(Online.new);
