import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/appointment.dart';
import '../models/customer.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/sale.dart';
import '../models/service.dart';
import '../utils/formatters.dart';
import 'mock/mock_repositories.dart';
import 'offline.dart';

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

  /// Everything waiting for the owner (UI-03 and the tab badge): new booking
  /// requests (Pending) and customers' cancellation requests.
  Future<List<Appointment>> pending();

  /// One customer's appointments, newest first (UI-06).
  Future<List<Appointment>> forCustomer(String customerId);

  /// One appointment (UI-04). Throws [StateError] when it does not exist.
  Future<Appointment> byId(String appointmentId);

  /// Whether any appointment uses the service (BR-15).
  Future<bool> hasBookings(String serviceId);

  /// Applies BR-07 via [Appointment.moveTo]; throws [StateError] if not allowed.
  Future<Appointment> changeStatus(
    String appointmentId,
    AppointmentStatus next,
  );
}

abstract interface class CustomerRepository {
  /// Only the customers a screen shows, e.g. `GET /customers?ids=a,b`.
  /// Fetching by id (not caching the full list) also picks up customers the
  /// WhatsApp bot created since the last load.
  Future<List<Customer>> byIds(Set<String> customerIds);

  /// Every customer with their profile, by name (UI-06 list).
  Future<List<Customer>> all();

  /// Creates or replaces the customer's `customer_profiles` row.
  Future<void> saveProfile(String customerId, CustomerProfile profile);
}

abstract interface class SalesRepository {
  /// Sales paid in one Malaysia-time month (UI-08). [mytMonth] is the 1st.
  Future<List<Sale>> forMonth(DateTime mytMonth);

  /// Records the payment for a completed appointment (FR-12). The returned
  /// sale carries the id the database gave it.
  Future<Sale> record(Sale sale);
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

  /// FR-07: subtracts the stock one visit of [serviceId] uses
  /// (`service_item_usage`), never below 0.
  Future<void> deductUsage(String serviceId);
}

/// True unless main.dart connected Supabase. In mock mode nothing is saved
/// beyond this app session, so the login screen says so.
final usingMockDataProvider = Provider<bool>((ref) => true);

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
final salesRepositoryProvider = Provider<SalesRepository>(
  (ref) => MockSalesRepository(),
);

/// An appointment joined with its customer and service, for UI-02 and UI-03.
class Booking {
  const Booking(this.appointment, this.customer, this.service);
  final Appointment appointment;
  final Customer customer;
  final Service service;

  Map<String, Object?> toJson() => {
    'appointment': appointment.toJson(),
    'customer': customer.toJson(),
    'service': service.toJson(),
  };

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
    Appointment.fromJson(j['appointment'] as Map<String, dynamic>),
    Customer.fromJson(j['customer'] as Map<String, dynamic>),
    Service.fromJson(j['service'] as Map<String, dynamic>),
  );
}

/// One MYT day's bookings in startAt order (UI-02). Key: `mytDayOf(...)`.
final dayBookingsProvider = FutureProvider.family<List<Booking>, DateTime>(
  (ref, mytDay) => _bookings(
    ref,
    'bookings:day:${mytDay.toIso8601String()}',
    ref.watch(appointmentRepositoryProvider).forDay(mytDay),
  ),
);

/// Booking and cancellation requests in startAt order (UI-03, tab badge).
final pendingBookingsProvider = FutureProvider<List<Booking>>(
  (ref) => _bookings(
    ref,
    'bookings:pending',
    ref.watch(appointmentRepositoryProvider).pending(),
  ),
);

/// One appointment with its customer and service (UI-04).
final bookingProvider = FutureProvider.family<Booking, String>(
  (ref, appointmentId) async => (await _bookings(
    ref,
    'bookings:id:$appointmentId',
    ref
        .watch(appointmentRepositoryProvider)
        .byId(appointmentId)
        .then((a) => [a]),
  )).single,
);

/// After an appointment changes: refresh every list that shows it.
void invalidateBookings(WidgetRef ref, Appointment changed) {
  ref
    ..invalidate(pendingBookingsProvider)
    ..invalidate(dayBookingsProvider(mytDayOf(changed.startAt)))
    ..invalidate(bookingProvider(changed.appointmentId));
  if (changed.customerId case final id?) {
    ref.invalidate(customerHistoryProvider(id));
  }
}

/// BR-12 Mark Completed: status to Completed (BR-07), a [Sale] for the
/// service's price paid by [method] (FR-12), and the service's stock deducted
/// (FR-07). Visit history (FR-11) is the customer's completed appointments,
/// so it follows the status. Throws [StateError] when the booking is no
/// longer Confirmed.
// shortcut: three requests, not one transaction; a failure after the status
// change leaves a completed visit without a sale. Move into one Supabase RPC
// if that happens in practice.
Future<Sale> completeBooking(
  WidgetRef ref,
  Booking b,
  PaymentMethod method,
) async {
  final done = await ref
      .read(appointmentRepositoryProvider)
      .changeStatus(b.appointment.appointmentId, AppointmentStatus.completed);
  invalidateBookings(ref, done);
  final sale = await ref
      .read(salesRepositoryProvider)
      .record(
        Sale(
          saleId: '',
          appointmentId: done.appointmentId,
          serviceId: b.service.serviceId,
          amountRm: b.service.priceRm,
          paymentMethod: method,
          paidAt: DateTime.now().toUtc(),
        ),
      );
  ref.invalidate(monthSalesProvider(mytMonthOf(sale.paidAt)));
  await ref.read(inventoryRepositoryProvider).deductUsage(b.service.serviceId);
  ref.invalidate(inventoryProvider);
  return sale;
}

/// Joins appointments with their customers (fetched by id) and the cached
/// service list, keeping the result on the device under [cacheKey] for
/// offline reads. All watches happen before the first await.
Future<List<Booking>> _bookings(
  Ref ref,
  String cacheKey,
  Future<List<Appointment>> query,
) => cachedRead(
  ref,
  cacheKey,
  _join(
    ref.watch(customerRepositoryProvider),
    ref.watch(servicesProvider.future),
    query,
  ),
  (list) => encodeAll(list, (b) => b.toJson()),
  (json) => decodeAll(json, Booking.fromJson),
);

Future<List<Booking>> _join(
  CustomerRepository customerRepo,
  Future<List<Service>> servicesFuture,
  Future<List<Appointment>> query,
) async {
  final appointments = await query;
  final (customers, services) = await (
    customerRepo.byIds({for (final a in appointments) ?a.customerId}),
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
              customerId: a.customerId ?? '',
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

/// Every customer by name (UI-06), kept on the device for offline reads.
final customersProvider = FutureProvider<List<Customer>>(
  (ref) => cachedRead(
    ref,
    'customers',
    ref.watch(customerRepositoryProvider).all(),
    (l) => encodeAll(l, (c) => c.toJson()),
    (j) => decodeAll(j, Customer.fromJson),
  ),
);

/// One customer by id (UI-06), fetched fresh so bot edits show up.
final customerProvider = FutureProvider.family<Customer?, String>((
  ref,
  customerId,
) async {
  final found = await ref.watch(customerRepositoryProvider).byIds({customerId});
  return found.firstOrNull;
});

/// One customer's appointments with their services, newest first (UI-06).
final customerHistoryProvider = FutureProvider.family<List<Booking>, String>(
  (ref, customerId) async => (await _bookings(
    ref,
    'bookings:customer:$customerId',
    ref.watch(appointmentRepositoryProvider).forCustomer(customerId),
  )).reversed.toList(),
);

/// After editing a profile: the list, the detail and schedule cards (which
/// show the allergy alert) all re-read it.
void invalidateCustomer(WidgetRef ref, String customerId) => ref
  ..invalidate(customersProvider)
  ..invalidate(customerProvider(customerId))
  ..invalidate(dayBookingsProvider);

/// Sales for one MYT month (UI-08). Key: `mytMonthOf(...)`.
final monthSalesProvider = FutureProvider.family<List<Sale>, DateTime>(
  (ref, month) => ref.watch(salesRepositoryProvider).forMonth(month),
);

/// Drops every cached list, e.g. on sign-in/out: rows hidden by RLS for one
/// session must not linger into the next.
void invalidateAllData(Ref ref) => ref
  ..invalidate(servicesProvider)
  ..invalidate(customersProvider)
  ..invalidate(customerProvider)
  ..invalidate(customerHistoryProvider)
  ..invalidate(dayBookingsProvider)
  ..invalidate(pendingBookingsProvider)
  ..invalidate(bookingProvider)
  ..invalidate(inventoryProvider)
  ..invalidate(monthSalesProvider);

final servicesProvider = FutureProvider<List<Service>>(
  (ref) => cachedRead(
    ref,
    'services',
    ref.watch(serviceRepositoryProvider).all(),
    (l) => encodeAll(l, (s) => s.toJson()),
    (j) => decodeAll(j, Service.fromJson),
  ),
);

/// Inventory with stock edits still waiting to sync laid on top.
final inventoryProvider = FutureProvider<List<InventoryItem>>((ref) async {
  final pending = ref.watch(pendingStockProvider);
  final list = await cachedRead(
    ref,
    'inventory',
    ref.watch(inventoryRepositoryProvider).all(),
    (l) => encodeAll(l, (i) => i.toJson()),
    (j) => decodeAll(j, InventoryItem.fromJson),
  );
  return [for (final i in list) pending[i.itemId] ?? i];
});

/// Stock edits made offline, newest per item, kept on the device and sent
/// when the connection returns (FR-07 offline, NFR-SUS-03, NFR-04).
// Only stock edits queue: status changes and sales need the server to settle
// races with the WhatsApp bot, so those stay online-only.
// shortcut: last write wins per item; add a server-side version check if two
// devices ever edit stock.
class PendingStock extends Notifier<Map<String, InventoryItem>> {
  static const _key = 'pending_stock';

  @override
  Map<String, InventoryItem> build() {
    ref.listen(onlineProvider, (was, now) {
      if (now && was == false) sync();
    });
    final saved = ref.read(localStoreProvider).read(_key);
    final items = saved == null
        ? const <InventoryItem>[]
        : decodeAll(jsonDecode(saved), InventoryItem.fromJson);
    // Edits queued before a restart go out as soon as the app is online.
    if (items.isNotEmpty && ref.read(onlineProvider)) Future.microtask(sync);
    return {for (final i in items) i.itemId: i};
  }

  void add(InventoryItem item) {
    state = {...state, item.itemId: item};
    _persist();
  }

  /// Sends queued edits in order. A network failure stops and keeps the rest
  /// for the next reconnect; an edit the server rejects for good (item
  /// deleted, invalid) is dropped so it cannot block the queue.
  Future<void> sync() async {
    final repo = ref.read(inventoryRepositoryProvider);
    for (final item in state.values.toList()) {
      try {
        await repo.save(item);
      } on StateError {
        // Item no longer exists on the server.
      } on ArgumentError {
        // Rejected by validation; retrying cannot help.
      } catch (_) {
        return;
      }
      // Re-edited while sending? Keep the newer one queued.
      if (identical(state[item.itemId], item)) {
        state = {...state}..remove(item.itemId);
        _persist();
      }
    }
  }

  void _persist() => ref
      .read(localStoreProvider)
      .write(
        _key,
        jsonEncode(encodeAll(state.values.toList(), (i) => i.toJson())),
      );
}

final pendingStockProvider =
    NotifierProvider<PendingStock, Map<String, InventoryItem>>(
      PendingStock.new,
    );

/// Follows the device connection; starts online, and stays online where the
/// connectivity plugin is missing.
class Online extends Notifier<bool> {
  @override
  bool build() {
    final sub = ref
        .watch(connectivityProvider)
        .listen((up) => state = up, onError: (Object _) {});
    ref.onDispose(sub.cancel);
    return true;
  }

  void set(bool value) => state = value;
}

final onlineProvider = NotifierProvider<Online, bool>(Online.new);
