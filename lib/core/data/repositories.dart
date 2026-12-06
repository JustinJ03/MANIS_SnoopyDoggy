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

/// Pending requests in startAt order (UI-03, tab badge).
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
  final list = await cachedRead(
    ref,
    'customers',
    ref.watch(customerRepositoryProvider).all(),
    (l) => encodeAll(l, (c) => c.toJson()),
    (j) => decodeAll(j, Customer.fromJson),
  );
  return [...list]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});

/// One customer's bookings, oldest first (UI-06 visit history).
final customerBookingsProvider = FutureProvider.family<List<Booking>, String>(
  (ref, customerId) => _bookings(
    ref,
    'bookings:customer:$customerId',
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
