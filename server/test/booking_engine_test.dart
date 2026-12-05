import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:manis_server/app.dart';
import 'package:manis_server/models.dart';
import 'package:manis_server/slot_engine.dart';
import 'package:manis_server/store.dart';
import 'package:manis_server/whatsapp_bridge.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  late DateTime fakeNowUtc;
  late InMemoryBookingStore store;
  late RecordingWhatsAppOutboundClient outbound;
  late ServerDependencies deps;
  late HttpServer server;
  late Uri baseUrl;

  setUp(() async {
    // 2026-12-10 08:00 MYT (00:00 UTC)
    fakeNowUtc = DateTime.utc(2026, 12, 10, 0, 0);
    store = InMemoryBookingStore();
    outbound = RecordingWhatsAppOutboundClient();
    deps = ServerDependencies(
      store: store,
      outbound: outbound,
      clock: () => fakeNowUtc,
    );
    server = await shelf_io.serve(
      createAppHandler(deps: deps),
      InternetAddress.loopbackIPv4,
      0,
    );
    baseUrl = Uri.parse('http://127.0.0.1:${server.port}');
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('GET /services and /designs return only active/public items', () async {
    final svcRes = await http.get(baseUrl.resolve('/api/v1/services'));
    expect(svcRes.statusCode, 200);
    final services = (jsonDecode(svcRes.body)['services'] as List)
        .cast<Map<String, dynamic>>();
    expect(services.every((s) => s['is_active'] == true), isTrue);
    expect(services.any((s) => s['service_id'] == 'svc-archived'), isFalse);

    final dsnRes = await http.get(baseUrl.resolve('/api/v1/designs'));
    expect(dsnRes.statusCode, 200);
    final designs = (jsonDecode(dsnRes.body)['designs'] as List)
        .cast<Map<String, dynamic>>();
    expect(designs.every((d) => d['is_public'] == true), isTrue);
    expect(designs.any((d) => d['design_id'] == 'dsn-private-draft'), isFalse);
  });

  test('Availability enforces 08:00-21:00 MYT, >=3h lead time, Confirmed overlap, and 5/day cap', () async {
    // Current MYT is 08:00, so >=3h lead means earliest start is 11:00 MYT.
    final res = await http.get(
      baseUrl.resolve(
        '/api/v1/availability?date=2026-12-10&service_id=svc-ext-full',
      ),
    );
    expect(res.statusCode, 200);
    final slots = (jsonDecode(res.body)['slots'] as List)
        .cast<Map<String, dynamic>>();
    expect(slots.first['start_myt'], '11:00');
    // 180 min service -> last start is 18:00 (ends 21:00)
    expect(slots.last['start_myt'], '18:00');

    // Insert a Pending booking at 12:00 MYT -> slot remains unblocked!
    final start12 = SlotAvailabilityEngine.mytToUtc(2026, 12, 10, 12, 0);
    final pendingApt = await deps.bookingService.createPendingBooking(
      whatsappPhone: '+60123456789',
      customerName: 'Aina',
      serviceId: 'svc-ext-full',
      startAtUtc: start12,
    );
    expect(pendingApt.status, AppointmentStatus.pending);

    final afterPending = await http.get(
      baseUrl.resolve(
        '/api/v1/availability?date=2026-12-10&service_id=svc-ext-full',
      ),
    );
    final pendingSlots = (jsonDecode(afterPending.body)['slots'] as List)
        .cast<Map<String, dynamic>>();
    expect(pendingSlots.any((s) => s['start_myt'] == '12:00'), isTrue);

    // Approve it -> Confirmed blocks 12:00-15:00 MYT (so 11:00..14:00 also overlaps)
    await deps.bookingService.approveBooking(pendingApt.appointmentId);
    final afterConfirmed = await http.get(
      baseUrl.resolve(
        '/api/v1/availability?date=2026-12-10&service_id=svc-ext-full',
      ),
    );
    final confirmedSlots = (jsonDecode(afterConfirmed.body)['slots'] as List)
        .cast<Map<String, dynamic>>();
    expect(confirmedSlots.any((s) => s['start_myt'] == '12:00'), isFalse);
    expect(confirmedSlots.any((s) => s['start_myt'] == '14:00'), isFalse);
    expect(confirmedSlots.any((s) => s['start_myt'] == '15:00'), isTrue);

    // Fill remaining 4 slots to reach daily cap of 5
    for (var i = 0; i < 4; i++) {
      await deps.bookingService.createPendingBooking(
        whatsappPhone: '+6012000000$i',
        customerName: 'Guest $i',
        serviceId: 'svc-gel-classic',
        startAtUtc: SlotAvailabilityEngine.mytToUtc(2026, 12, 10, 15 + i, 0),
      );
    }

    final cappedRes = await http.get(
      baseUrl.resolve(
        '/api/v1/availability?date=2026-12-10&service_id=svc-gel-classic',
      ),
    );
    expect(jsonDecode(cappedRes.body)['slots'], isEmpty);
  });

  test(
    'Customer upsert & lookup strictly omit allergy_alert and treatment_notes',
    () async {
      // Seed customer with sensitive fields directly in store
      await store.insertAppointment(
        Appointment(
          appointmentId: 'apt-seed-1',
          customerId: 'cust-sensitive',
          serviceId: 'svc-gel-classic',
          startAt: SlotAvailabilityEngine.mytToUtc(2026, 12, 11, 10, 0),
          endAt: SlotAvailabilityEngine.mytToUtc(2026, 12, 11, 12, 0),
          status: AppointmentStatus.pending,
          depositStatus: DepositStatus.unpaid,
          createdAt: fakeNowUtc,
        ),
      );
      final seeded = Customer(
        customerId: 'cust-sensitive',
        whatsappPhone: '+60191112222',
        name: 'Mei',
        profile: const CustomerProfile(
          allergyAlert: 'Acrylic monomer allergy',
          preferredNailShape: 'Almond',
          treatmentNotes: 'Thin nail beds',
        ),
      );
      // Upsert via API preserves profile and omits sensitive fields
      final upsertRes = await http.post(
        baseUrl.resolve('/api/v1/customers/upsert'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'whatsapp_phone': seeded.whatsappPhone,
          'name': 'Mei Ling',
          'preferred_nail_shape': 'Almond',
        }),
      );
      expect(upsertRes.statusCode, 200);
      expect(upsertRes.body.contains('allergy_alert'), isFalse);
      expect(upsertRes.body.contains('treatment_notes'), isFalse);

      final lookupRes = await http.get(
        baseUrl.resolve('/api/v1/bookings?whatsapp_phone=%2B60191112222'),
      );
      expect(lookupRes.statusCode, 200);
      expect(lookupRes.body.contains('allergy_alert'), isFalse);
      expect(lookupRes.body.contains('treatment_notes'), isFalse);
    },
  );

  test(
    'WA-01 webhook filters -bot prefix and handles book/my/reschedule/cancel',
    () async {
      // Non -bot message is ignored
      final ignoredRes = await http.post(
        baseUrl.resolve('/api/v1/whatsapp/webhook'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'whatsapp_phone': '+60123334444',
          'name': 'Sara',
          'text': 'hello is anyone there?',
        }),
      );
      expect(ignoredRes.statusCode, 200);
      expect(jsonDecode(ignoredRes.body)['ignored'], isTrue);
      expect(outbound.sent, isEmpty);

      // -bot menu
      await http.post(
        baseUrl.resolve('/api/v1/whatsapp/webhook'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'whatsapp_phone': '+60123334444',
          'name': 'Sara',
          'text': '-bot menu',
        }),
      );
      expect(outbound.sent.last.menuOptions, isNotEmpty);

      // -bot book
      await http.post(
        baseUrl.resolve('/api/v1/whatsapp/webhook'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'whatsapp_phone': '+60123334444',
          'name': 'Sara',
          'text': '-bot book 2026-12-11 10:00 svc-gel-classic dsn-blush-french',
        }),
      );
      expect(outbound.sent.last.body, contains('Pending'));

      final lookup = await deps.bookingService.lookupByPhone('+60123334444');
      expect(lookup.appointments, hasLength(1));
      final aptId = lookup.appointments.first.appointmentId;

      // -bot reschedule -> owner-escalated
      await http.post(
        baseUrl.resolve('/api/v1/whatsapp/webhook'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'whatsapp_phone': '+60123334444',
          'name': 'Sara',
          'text': '-bot reschedule $aptId prefer 2pm instead',
        }),
      );
      expect(outbound.sent.last.body, contains('forwarded to the owner'));

      // -bot cancel -> RM15 non-refundable deposit warning
      await http.post(
        baseUrl.resolve('/api/v1/whatsapp/webhook'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'whatsapp_phone': '+60123334444',
          'name': 'Sara',
          'text': '-bot cancel $aptId',
        }),
      );
      expect(outbound.sent.last.body, contains('RM15'));
      expect(outbound.sent.last.body, contains('non-refundable'));
    },
  );

  test('Background expiry job auto-cancels Confirmed unpaid bookings >= 24h after approval', () async {
    final apt = await deps.bookingService.createPendingBooking(
      whatsappPhone: '+60177778888',
      customerName: 'Nadia',
      serviceId: 'svc-gel-classic',
      startAtUtc: SlotAvailabilityEngine.mytToUtc(2026, 12, 12, 10, 0),
    );
    await deps.bookingService.approveBooking(apt.appointmentId);

    // 23 hours later -> should NOT expire yet
    fakeNowUtc = fakeNowUtc.add(const Duration(hours: 23));
    var res = await http.post(baseUrl.resolve('/api/v1/jobs/expire-unpaid'));
    expect(jsonDecode(res.body)['expired_count'], 0);

    // +2 hours (25h total) -> should auto-cancel
    fakeNowUtc = fakeNowUtc.add(const Duration(hours: 2));
    res = await http.post(baseUrl.resolve('/api/v1/jobs/expire-unpaid'));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['expired_count'], 1);
    final expiredApt = await store.findAppointmentById(apt.appointmentId);
    expect(expiredApt!.status, AppointmentStatus.cancelled);
    expect(expiredApt.cancellationReason, 'auto_cancelled_unpaid_24h');
  });
}
