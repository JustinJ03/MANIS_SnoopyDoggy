import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/appointment.dart';
import '../models/customer.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/sale.dart';
import '../models/service.dart';
import 'repositories.dart';
import '../providers/data_providers.dart';

/// Watches Supabase Realtime changes on `public.appointments` and invalidates
/// [pendingBookingsProvider] whenever a booking is inserted, updated, or deleted.
/// Defaults to a no-op in mock/test mode; overridden in `main.dart` when
/// Supabase is initialized.
final appointmentsRealtimeProvider = Provider<void>((ref) {});

Provider<void> supabaseAppointmentsRealtimeProvider(SupabaseClient client) {
  return Provider<void>((ref) {
    final channel = client
        .channel('appointments-realtime')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'appointments',
          callback: (_) {
            ref.invalidate(pendingBookingsProvider);
          },
        )
        .subscribe();

    ref.onDispose(() {
      client.removeChannel(channel);
    });
  });
}

class SupabaseAppointmentRepository implements AppointmentRepository {
  SupabaseAppointmentRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'appointments';
  static const _columns =
      'appointment_id, customer_id, service_id, start_at, end_at, status, '
      'booking_source,created_at';

  @override
  Future<List<Appointment>> forDay(DateTime mytDay) async {
    final startUtc = DateTime.utc(
      mytDay.year,
      mytDay.month,
      mytDay.day,
    ).subtract(const Duration(hours: 8));
    final endUtc = startUtc.add(const Duration(days: 1));
    final rows = await _client
        .from(_table)
        .select(_columns)
        .gte('start_at', startUtc.toIso8601String())
        .lt('start_at', endUtc.toIso8601String())
        .order('start_at');
    return _withDeposits(rows);
  }

  @override
  Future<List<Appointment>> pending() async {
    final rows = await _client
        .from(_table)
        .select(_columns)
        // Same spellings as AppointmentStatus.parse; `*` is PostgREST's `%`.
        .or(
          'status.ilike.pending,'
          'status.ilike.*cancel*request*,'
          'status.ilike.*pending*cancel*',
        )
        .order('start_at');
    return _withDeposits(rows);
  }

  @override
  Future<List<Appointment>> forCustomer(String customerId) async {
    final rows = await _client
        .from(_table)
        .select(_columns)
        .eq('customer_id', customerId)
        .order('start_at', ascending: false);
    return _withDeposits(rows);
  }

  @override
  Future<Appointment> byId(String appointmentId) async {
    final row = await _client
        .from(_table)
        .select(_columns)
        .eq('appointment_id', appointmentId)
        .maybeSingle();
    if (row == null) throw StateError('Appointment not found.');
    final [found] = await _withDeposits([row]);
    return found;
  }

  @override
  Future<Appointment> createManualBooking({
    required String customerId,
    required String serviceId,
    required DateTime startAt,
    required DateTime endAt,
  }) async {
    final mytStart = startAt.toUtc().add(const Duration(hours: 8));
    final mytDay = DateTime.utc(mytStart.year, mytStart.month, mytStart.day);
    final existing = await forDay(mytDay);
    final active = [
      for (final a in existing)
        if (a.status.holdsSlot) a,
    ];
    if (active.length >= dailyCap) {
      throw StateError('This day has reached the $dailyCap-booking daily cap.');
    }
    final overlaps = active.any(
      (a) => startAt.isBefore(a.endAt) && endAt.isAfter(a.startAt),
    );
    if (overlaps) {
      throw StateError('This time overlaps an existing booking.');
    }
    final row = await _client
        .from(_table)
        .insert({
          'customer_id': customerId,
          'service_id': serviceId,
          'start_at': startAt.toUtc().toIso8601String(),
          'end_at': endAt.toUtc().toIso8601String(),
          'status': AppointmentStatus.confirmed.label,
          'booking_source': 'Manual Booking',
        })
        .select(_columns)
        .single();
    return _fromJson(row, DepositStatus.received);
  }

  @override
  Future<bool> hasBookings(String serviceId) async {
    final rows = await _client
        .from(_table)
        .select('appointment_id')
        .eq('service_id', serviceId)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<Appointment> changeStatus(
    String appointmentId,
    AppointmentStatus next,
  ) async {
    final existingRow = await _client
        .from(_table)
        .select(_columns)
        .eq('appointment_id', appointmentId)
        .maybeSingle();
    if (existingRow == null) throw StateError('Appointment not found.');
    final [current] = await _withDeposits([existingRow]);
    final updated = current.moveTo(next);

    // Only update if nobody else (bot, another device) changed it meanwhile,
    // so BR-07 holds across clients.
    final savedRow = await _client
        .from(_table)
        .update({'status': updated.status.label})
        .eq('appointment_id', appointmentId)
        .eq('status', existingRow['status'] as Object)
        .select(_columns)
        .maybeSingle();
    if (savedRow == null) {
      final now = await _client
          .from(_table)
          .select('status')
          .eq('appointment_id', appointmentId)
          .maybeSingle();
      if (now != null && now['status'] == existingRow['status']) {
        // Row unchanged yet nothing updated: RLS refused the write (e.g. the
        // session expired). Not a BR-07 conflict, so don't say "already
        // updated".
        throw const PostgrestException(
          message:
              "Couldn't save: Supabase refused the update. "
              'Sign out and back in, then try again.',
        );
      }
      throw StateError('Appointment was changed elsewhere.');
    }
    return _fromJson(savedRow, updated.depositStatus);
  }

  // shortcut: Supabase has no requested-time column yet, so no reschedule
  // request can reach this; implement with backend #47.
  @override
  Future<Appointment> approveReschedule(String appointmentId) =>
      throw StateError('Reschedule requests need backend #47.');

  /// `appointments` has no deposit column: read each booking's latest
  /// `deposit_proofs` row (`booking_id` → `appointment_id`).
  Future<List<Appointment>> _withDeposits(
    List<Map<String, dynamic>> rows,
  ) async {
    final ids = [
      for (final r in rows)
        if (AppointmentStatus.parse(r['status']) == AppointmentStatus.pending)
          r['appointment_id'].toString(),
    ];
    final proofStatus = <String, Object?>{};
    if (ids.isNotEmpty) {
      final proofs = await _client
          .from('deposit_proofs')
          .select('booking_id, status, uploaded_at')
          .inFilter('booking_id', ids)
          .order('uploaded_at');
      // Ascending, so the latest proof per booking wins.
      for (final p in proofs) {
        proofStatus[p['booking_id'].toString()] = p['status'];
      }
    }
    return [
      for (final r in rows)
        _fromJson(
          r,
          _depositFor(r, proofStatus[r['appointment_id'].toString()]),
        ),
    ];
  }

  static DepositStatus _depositFor(Map<String, dynamic> row, Object? proof) =>
      switch (AppointmentStatus.parse(row['status'])) {
        // Confirming a request means the RM15 deposit was received.
        AppointmentStatus.confirmed ||
        AppointmentStatus.completed ||
        AppointmentStatus.cancellationRequested ||
        AppointmentStatus.rescheduleRequested => DepositStatus.received,
        _ => DepositStatus.fromProofStatus(proof),
      };

  static Appointment _fromJson(Map<String, dynamic> j, DepositStatus deposit) {
    final startAt = DateTime.parse(j['start_at'].toString()).toUtc();
    final rawEnd = j['end_at']?.toString();
    final endAt = (rawEnd == null || rawEnd.isEmpty)
        ? startAt.add(const Duration(minutes: minDuration))
        : DateTime.parse(rawEnd).toUtc();
    final rawCreated = j['created_at']?.toString();
    final rawSource = j['booking_source']?.toString().trim() ?? '';
    return Appointment(
      appointmentId: j['appointment_id'].toString(),
      customerId: j['customer_id']?.toString(),
      serviceId: j['service_id'].toString(),
      startAt: startAt,
      endAt: endAt,
      createdAt: rawCreated == null ? null : DateTime.tryParse(rawCreated),
      status: AppointmentStatus.parse(j['status']),
      depositStatus: deposit,
      bookingSource: rawSource.isNotEmpty ? rawSource : 'WhatsApp',
    );
  }
}

class SupabaseCustomerRepository implements CustomerRepository {
  SupabaseCustomerRepository(this._client);

  @override
  Future<Customer> findOrCreate({
    required String name,
    required String whatsappPhone,
  }) async {
    final cleanName = name.trim();
    final cleanPhone = whatsappPhone.trim();
    if (cleanName.isEmpty) throw ArgumentError('Customer name is required.');
    if (cleanPhone.isEmpty) throw ArgumentError('WhatsApp number is required.');

    final existing = await _client
        .from('customers')
        .select(_columns)
        .eq('whatsapp_phone', cleanPhone)
        .maybeSingle();
    if (existing != null) {
      final id = existing['customer_id'].toString();
      final profiles = await _profiles(
        _client
            .from('customer_profiles')
            .select(_profileColumns)
            .eq('customer_id', id),
      );
      return _customer(existing, profiles);
    }

    final created = await _client
        .from('customers')
        .insert({'name': cleanName, 'whatsapp_phone': cleanPhone})
        .select(_columns)
        .single();
    return _customer(created, const {});
  }

  final SupabaseClient _client;
  static const _columns = 'customer_id, whatsapp_phone, name';
  static const _profileColumns =
      'customer_id, preferred_nail_shape, allergy_alert, treatment_notes';

  @override
  Future<List<Customer>> byIds(Set<String> customerIds) async {
    if (customerIds.isEmpty) return const [];
    final ids = customerIds.toList();
    final (rows, profiles) = await (
      _client.from('customers').select(_columns).inFilter('customer_id', ids),
      _profiles(
        _client
            .from('customer_profiles')
            .select(_profileColumns)
            .inFilter('customer_id', ids),
      ),
    ).wait;
    return [for (final r in rows) _customer(r, profiles)];
  }

  @override
  Future<List<Customer>> all() async {
    final (rows, profiles) = await (
      _client
          .from('customers')
          .select(_columns)
          .order('name', nullsFirst: false),
      _profiles(_client.from('customer_profiles').select(_profileColumns)),
    ).wait;
    return [for (final r in rows) _customer(r, profiles)];
  }

  @override
  Future<void> saveProfile(String customerId, CustomerProfile profile) async {
    String? clean(String? v) => (v?.trim().isEmpty ?? true) ? null : v!.trim();
    // customer_id is unique, so this updates the row or creates it
    // (profile_id comes from the column default).
    await _client.from('customer_profiles').upsert({
      'customer_id': customerId,
      'preferred_nail_shape': clean(profile.preferredNailShape),
      'allergy_alert': clean(profile.allergyAlert),
      'treatment_notes': clean(profile.treatmentNotes),
    }, onConflict: 'customer_id');
  }

  @override
  Future<Customer> save(Customer customer) async {
    final name = customer.name.trim();
    if (name.isEmpty) {
      throw ArgumentError('Customer name is required.');
    }
    final phone = customer.whatsappPhone.trim();
    if (phone.isEmpty) {
      throw ArgumentError('WhatsApp number is required.');
    }
    await _client
        .from('customers')
        .update({'name': name, 'whatsapp_phone': phone})
        .eq('customer_id', customer.customerId)
        .select('customer_id')
        .single();
    await saveProfile(customer.customerId, customer.profile);
    return Customer(
      customerId: customer.customerId,
      whatsappPhone: phone,
      name: name,
      profile: customer.profile,
    );
  }

  @override
  Future<void> delete(String customerId) async {
    await _client
        .from('customer_profiles')
        .delete()
        .eq('customer_id', customerId);
    await _client.from('chat_messages').delete().eq('customer_id', customerId);
    try {
      await _client
          .from('notifications')
          .update({'customer_id': null})
          .eq('customer_id', customerId);
    } on PostgrestException catch (e) {
      // Tolerate deployments without a notifications table.
      if (e.code != 'PGRST205' && e.code != '42P01') rethrow;
    }
    // `appointments.customer_id` is nullable: detaching preserves historical
    // bookings and sales ledger rows without violating foreign keys.
    await _client
        .from('appointments')
        .update({'customer_id': null})
        .eq('customer_id', customerId);
    await _client.from('customers').delete().eq('customer_id', customerId);
  }

  /// A separate query, not an embed, so RLS on customer_profiles (admin-only)
  /// degrades to "no profile" instead of failing the whole screen.
  static Future<Map<String, CustomerProfile>> _profiles(
    Future<List<Map<String, dynamic>>> query,
  ) async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await query;
    } catch (_) {
      return const {};
    }
    return {
      for (final p in rows)
        p['customer_id'].toString(): CustomerProfile(
          preferredNailShape: p['preferred_nail_shape']?.toString(),
          allergyAlert: p['allergy_alert']?.toString(),
          treatmentNotes: p['treatment_notes']?.toString(),
        ),
    };
  }

  static Customer _customer(
    Map<String, dynamic> r,
    Map<String, CustomerProfile> profiles,
  ) {
    final id = r['customer_id'].toString();
    final phone = (r['whatsapp_phone'] ?? '').toString();
    final name = r['name']?.toString().trim() ?? '';
    return Customer(
      customerId: id,
      whatsappPhone: phone,
      // `name` is nullable: bot-created customers may only have a number.
      name: name.isNotEmpty ? name : (phone.isNotEmpty ? phone : 'Customer'),
      profile: profiles[id] ?? const CustomerProfile(),
    );
  }
}

class SupabaseSalesRepository implements SalesRepository {
  SupabaseSalesRepository(this._client);

  final SupabaseClient _client;

  static const _columns =
      'sale_id, appointment_id, service_type, amount_rm, payment_method, '
      'paid_at, image';

  @override
  Future<List<Sale>> forMonth(DateTime mytMonth) async {
    const myt = Duration(hours: 8);
    final startUtc = DateTime.utc(mytMonth.year, mytMonth.month).subtract(myt);
    final endUtc = DateTime.utc(
      mytMonth.year,
      mytMonth.month + 1,
    ).subtract(myt);
    final rows = await _client
        .from('sales')
        .select(
          'sale_id, appointment_id, service_type, amount_rm, payment_method, '
          'paid_at',
        )
        .gte('paid_at', startUtc.toIso8601String())
        .lt('paid_at', endUtc.toIso8601String())
        .order('paid_at');
    // The appointment's service is authoritative; sales.service_type (a uuid)
    // is the fallback for sales whose appointment is gone.
    final appointmentIds = {
      for (final r in rows)
        if (r['appointment_id'] != null) r['appointment_id'].toString(),
    };
    final serviceOf = <String, String>{};
    if (appointmentIds.isNotEmpty) {
      final appts = await _client
          .from('appointments')
          .select('appointment_id, service_id')
          .inFilter('appointment_id', appointmentIds.toList());
      for (final a in appts) {
        serviceOf[a['appointment_id'].toString()] = a['service_id'].toString();
      }
    }
    return [
      for (final r in rows)
        Sale(
          saleId: r['sale_id'].toString(),
          appointmentId: (r['appointment_id'] ?? '').toString(),
          serviceId:
              serviceOf[r['appointment_id']?.toString()] ??
              r['service_type']?.toString(),
          amountRm: double.tryParse((r['amount_rm'] ?? 0).toString()) ?? 0,
          paymentMethod: PaymentMethod.parse(r['payment_method']),
          paidAt: DateTime.parse(r['paid_at'].toString()).toUtc(),
        ),
    ];
  }

  @override
  Future<List<Sale>> forCustomer(String customerId) async {
    final appts = await _client
        .from('appointments')
        .select('appointment_id, service_id')
        .eq('customer_id', customerId);
    if (appts.isEmpty) return const [];
    final serviceOf = {
      for (final a in appts)
        a['appointment_id'].toString(): a['service_id'].toString(),
    };
    final rows = await _client
        .from('sales')
        .select(_columns)
        .inFilter('appointment_id', serviceOf.keys.toList())
        .order('paid_at', ascending: false);
    return [for (final r in rows) _fromJson(r, serviceOf)];
  }

  static Sale _fromJson(
    Map<String, dynamic> r,
    Map<String, String> serviceOf,
  ) => Sale(
    saleId: r['sale_id'].toString(),
    appointmentId: (r['appointment_id'] ?? '').toString(),
    serviceId:
        serviceOf[r['appointment_id']?.toString()] ??
        r['service_type']?.toString(),
    amountRm: double.tryParse((r['amount_rm'] ?? 0).toString()) ?? 0,
    paymentMethod: PaymentMethod.parse(r['payment_method']),
    paidAt: DateTime.parse(r['paid_at'].toString()).toUtc(),
    image: r['image']?.toString(),
  );

  @override
  Future<Sale> record(Sale sale) async {
    final row = await _client
        .from('sales')
        .insert({
          'appointment_id': sale.appointmentId,
          // `service_type` holds the service's uuid, as forMonth reads it.
          'service_type': sale.serviceId,
          'amount_rm': sale.amountRm,
          'payment_method': sale.paymentMethod?.label,
          'paid_at': sale.paidAt.toIso8601String(),
        })
        .select('sale_id')
        .single();
    return Sale(
      saleId: row['sale_id'].toString(),
      appointmentId: sale.appointmentId,
      serviceId: sale.serviceId,
      amountRm: sale.amountRm,
      paymentMethod: sale.paymentMethod,
      paidAt: sale.paidAt,
    );
  }
}

class SupabaseInventoryRepository implements InventoryRepository {
  SupabaseInventoryRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'inventory_items';

  @override
  Future<List<InventoryItem>> all() async {
    final rows = await _client.from(_table).select().order('name');
    return [for (final r in rows) _fromJson(r)];
  }

  @override
  Future<InventoryItem> save(InventoryItem item) async {
    if (item.quantity < 0 || item.reorderLevel < 0) {
      throw ArgumentError('Stock cannot go below 0.');
    }
    final name = item.name.trim(), unit = item.unit.trim();
    if (name.isEmpty || unit.isEmpty) {
      throw ArgumentError('Name and unit are required.');
    }
    final payload = {
      'name': name,
      'unit': unit,
      'quantity': item.quantity,
      'reorder_level': item.reorderLevel,
    };
    final row = item.itemId.isEmpty
        ? await _client.from(_table).insert(payload).select().single()
        : await _client
              .from(_table)
              .update(payload)
              .eq('item_id', item.itemId)
              .select()
              .single();
    return _fromJson(row);
  }

  @override
  Future<void> deductUsage(String serviceId) async {
    final usage = await _client
        .from('service_item_usage')
        .select('item_id, quantity_used')
        .eq('service_id', serviceId);
    if (usage.isEmpty) return;
    final used = <String, int>{
      for (final u in usage)
        u['item_id'].toString(): (u['quantity_used'] as num?)?.toInt() ?? 0,
    };
    final items = await _client
        .from(_table)
        .select('item_id, quantity')
        .inFilter('item_id', used.keys.toList());
    // shortcut: read-then-write per item, so two completions at the same
    // moment can both read the old quantity; use an RPC if that matters.
    for (final i in items) {
      final id = i['item_id'].toString();
      final left = ((i['quantity'] as num?)?.toInt() ?? 0) - used[id]!;
      await _client
          .from(_table)
          .update({'quantity': left < 0 ? 0 : left})
          .eq('item_id', id);
    }
  }

  @override
  Future<void> delete(String itemId) async {
    await _client.from('service_item_usage').delete().eq('item_id', itemId);
    await _client.from(_table).delete().eq('item_id', itemId);
  }

  static InventoryItem _fromJson(Map<String, dynamic> j) => InventoryItem(
    itemId: j['item_id'].toString(),
    name: (j['name'] ?? '').toString(),
    unit: (j['unit'] ?? '').toString(),
    quantity: (j['quantity'] as num?)?.toInt() ?? 0,
    reorderLevel: (j['reorder_level'] as num?)?.toInt() ?? 0,
  );
}

class SupabaseServiceRepository implements ServiceRepository {
  SupabaseServiceRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'services';

  @override
  Future<List<Service>> all() async {
    final rows = await _client
        .from(_table)
        .select(
          'service_id, name, service_type, price_rm, duration_max, is_active',
        )
        .order('service_type')
        .order('name');
    return [for (final r in rows) _fromJson(r)];
  }

  @override
  Future<Service> save(Service service) async {
    final payload = {
      'name': service.name,
      'service_type': service.serviceType,
      'price_rm': service.priceRm,
      'duration_max': service.durationMax,
      'is_active': service.isActive,
    };
    final row = service.serviceId.isEmpty
        ? await _client.from(_table).insert(payload).select().single()
        : await _client
              .from(_table)
              .update(payload)
              .eq('service_id', service.serviceId)
              .select()
              .single();
    return _fromJson(row);
  }

  @override
  Future<bool> delete(String serviceId) async {
    final used = await _client
        .from('appointments')
        .select('appointment_id')
        .eq('service_id', serviceId)
        .limit(1);
    if (used.isNotEmpty) {
      await _client
          .from(_table)
          .update({'is_active': false})
          .eq('service_id', serviceId);
      return false;
    }
    await _client.from(_table).delete().eq('service_id', serviceId);
    return true;
  }

  static Service _fromJson(Map<String, dynamic> j) => Service(
    serviceId: j['service_id'].toString(),
    name: (j['name'] ?? '').toString(),
    serviceType: (j['service_type'] ?? '').toString(),
    // `numeric` arrives as num or, for large values, as a string.
    priceRm: double.tryParse((j['price_rm'] ?? 0).toString()) ?? 0,
    durationMax: (j['duration_max'] as num?)?.toInt() ?? minDuration,
    isActive: j['is_active'] as bool? ?? true,
  );
}
