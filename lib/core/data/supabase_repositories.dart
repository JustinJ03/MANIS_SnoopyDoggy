import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/appointment.dart';
import '../models/customer.dart';
import '../models/enums.dart';
import 'repositories.dart';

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
        .select()
        .gte('start_at', startUtc.toIso8601String())
        .lt('start_at', endUtc.toIso8601String())
        .order('start_at');
    return [for (final r in rows) _fromJson(r)];
  }

  @override
  Future<List<Appointment>> pending() async {
    final rows = await _client
        .from(_table)
        .select()
        .ilike('status', 'pending')
        .order('start_at');
    return [for (final r in rows) _fromJson(r)];
  }

  @override
  Future<List<Appointment>> forCustomer(String customerId) async {
    final rows = await _client
        .from(_table)
        .select()
        .eq('customer_id', customerId)
        .order('start_at');
    return [for (final r in rows) _fromJson(r)];
  }

  @override
  Future<Appointment> byId(String appointmentId) async {
    final row = await _client
        .from(_table)
        .select()
        .eq('appointment_id', appointmentId)
        .maybeSingle();
    if (row == null) throw StateError('Appointment not found.');
    return _fromJson(row);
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
    AppointmentStatus next, {
    DepositStatus? depositStatus,
  }) async {
    final existingRow = await _client
        .from(_table)
        .select()
        .eq('appointment_id', appointmentId)
        .single();
    final current = _fromJson(existingRow);
    final updated = current.moveTo(next, depositStatus: depositStatus);

    final payload = <String, dynamic>{
      'status': updated.status.label,
      'deposit_status': updated.depositStatus == DepositStatus.received
          ? 'received'
          : 'unpaid',
    };

    final savedRow = await _client
        .from(_table)
        .update(payload)
        .eq('appointment_id', appointmentId)
        .select()
        .single();
    return _fromJson(savedRow);
  }

  static Appointment _fromJson(Map<String, dynamic> j) {
    final rawStatus = (j['status'] ?? 'pending').toString().toLowerCase();
    final status = switch (rawStatus) {
      'confirmed' => AppointmentStatus.confirmed,
      'completed' => AppointmentStatus.completed,
      'cancelled' => AppointmentStatus.cancelled,
      _ => AppointmentStatus.pending,
    };

    final rawDeposit = (j['deposit_status'] ?? 'unpaid')
        .toString()
        .toLowerCase();
    final depositStatus = rawDeposit.contains('received')
        ? DepositStatus.received
        : DepositStatus.unpaid;

    final startAt = DateTime.parse(j['start_at'].toString()).toUtc();
    final rawEnd = j['end_at']?.toString();
    final endAt = (rawEnd == null || rawEnd.isEmpty)
        ? startAt.add(const Duration(hours: 2))
        : DateTime.parse(rawEnd).toUtc();

    return Appointment(
      appointmentId: (j['appointment_id'] ?? j['id']).toString(),
      customerId: j['customer_id'].toString(),
      serviceId: j['service_id'].toString(),
      designId: j['design_id']?.toString(),
      startAt: startAt,
      endAt: endAt,
      status: status,
      depositStatus: depositStatus,
    );
  }
}

class SupabaseCustomerRepository implements CustomerRepository {
  SupabaseCustomerRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'customers';

  @override
  Future<List<Customer>> byIds(Set<String> customerIds) async {
    if (customerIds.isEmpty) return const [];
    final rows = await _client
        .from(_table)
        .select()
        .inFilter('customer_id', customerIds.toList());
    return [for (final r in rows) _fromJson(r)];
  }

  @override
  Future<List<Customer>> all() async {
    final rows = await _client.from(_table).select().order('name');
    return [for (final r in rows) _fromJson(r)];
  }

  /// Profile columns are read when present so allergy badges (FR-11) show.
  static Customer _fromJson(Map<String, dynamic> r) => Customer(
    customerId: (r['customer_id'] ?? r['id']).toString(),
    whatsappPhone: (r['whatsapp_phone'] ?? '').toString(),
    name: (r['name'] ?? '').toString(),
    profile: CustomerProfile(
      allergyAlert: r['allergy_alert']?.toString(),
      preferredNailShape: r['preferred_nail_shape']?.toString(),
      treatmentNotes: r['treatment_notes']?.toString(),
    ),
  );
}
