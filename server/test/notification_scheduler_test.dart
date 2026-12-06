import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:manis_server/app.dart';
import 'package:manis_server/models.dart';
import 'package:manis_server/notification_service.dart';
import 'package:manis_server/slot_engine.dart';
import 'package:manis_server/store.dart';
import 'package:manis_server/whatsapp_bridge.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  late DateTime fakeNowUtc;
  late InMemoryBookingStore store;
  late RecordingWhatsAppOutboundClient whatsapp;
  late RecordingPushNotificationClient push;
  late RecordingEmailFallbackClient email;
  late ServerDependencies deps;
  late HttpServer server;
  late Uri baseUrl;

  setUp(() async {
    // 2026-12-10 08:00 MYT (00:00 UTC)
    fakeNowUtc = DateTime.utc(2026, 12, 10, 0, 0);
    store = InMemoryBookingStore();
    whatsapp = RecordingWhatsAppOutboundClient();
    push = RecordingPushNotificationClient();
    email = RecordingEmailFallbackClient();
    deps = ServerDependencies(
      store: store,
      outbound: whatsapp,
      pushClient: push,
      emailClient: email,
      ownerEmail: 'cashlyn@manis.test',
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

  test('24h reminder dispatches once for Confirmed bookings and deduplicates via sentAt', () async {
    // 1. Confirmed booking in 10h (18:00-20:00 MYT) -> SHOULD trigger
    final confirmedSoon = await deps.bookingService.createPendingBooking(
      whatsappPhone: '+60123456789',
      customerName: 'Aina',
      serviceId: 'svc-gel-classic',
      startAtUtc: fakeNowUtc.add(const Duration(hours: 10)),
    );
    await deps.bookingService.approveBooking(confirmedSoon.appointmentId);

    // 2. Pending booking in 8h (16:00-18:00 MYT) -> should NOT trigger (not Confirmed)
    await deps.bookingService.createPendingBooking(
      whatsappPhone: '+60120000001',
      customerName: 'Pending Guest',
      serviceId: 'svc-gel-classic',
      startAtUtc: fakeNowUtc.add(const Duration(hours: 8)),
    );

    // 3. Confirmed booking in 30h -> should NOT trigger (>24h away)
    final confirmedLater = await deps.bookingService.createPendingBooking(
      whatsappPhone: '+60120000002',
      customerName: 'Future Guest',
      serviceId: 'svc-gel-classic',
      startAtUtc: SlotAvailabilityEngine.mytToUtc(2026, 12, 11, 16, 0),
    );
    await deps.bookingService.approveBooking(confirmedLater.appointmentId);

    // First scheduler run
    final res1 = await http.post(
      baseUrl.resolve('/api/v1/jobs/run-notifications'),
    );
    expect(res1.statusCode, 200);
    expect(jsonDecode(res1.body)['reminders_dispatched'], 2); // WA + push
    expect(whatsapp.sent, hasLength(1));
    expect(whatsapp.sent.first.toPhone, '+60123456789');
    expect(push.sent, hasLength(1));
    expect(email.sent, isEmpty);

    // Verify Notification records have sent_at and exact schema values
    final notifRes = await http.get(baseUrl.resolve('/api/v1/notifications'));
    final notifications = (jsonDecode(notifRes.body)['notifications'] as List)
        .cast<Map<String, dynamic>>();
    expect(notifications, hasLength(2));
    expect(
      notifications.every(
        (n) => n['type'] == 'reminder' && n['sent_at'] != null,
      ),
      isTrue,
    );
    expect(notifications.map((n) => n['channel']).toSet(), {
      'WhatsApp',
      'push',
    });

    // Second scheduler run 15 minutes later -> 0 duplicates
    fakeNowUtc = fakeNowUtc.add(const Duration(minutes: 15));
    final res2 = await http.post(
      baseUrl.resolve('/api/v1/jobs/run-notifications'),
    );
    expect(jsonDecode(res2.body)['reminders_dispatched'], 0);
    expect(whatsapp.sent, hasLength(1));
    expect(push.sent, hasLength(1));
  });

  test('Owner notification falls back to SMTP email when push fails', () async {
    push.shouldFail = true;

    final apt = await deps.bookingService.createPendingBooking(
      whatsappPhone: '+60198887777',
      customerName: 'Mei',
      serviceId: 'svc-gel-classic',
      startAtUtc: fakeNowUtc.add(const Duration(hours: 10)),
    );
    await deps.bookingService.approveBooking(apt.appointmentId);

    final res = await http.post(
      baseUrl.resolve('/api/v1/jobs/run-notifications'),
    );
    expect(res.statusCode, 200);
    expect(push.sent, isEmpty);
    expect(email.sent, hasLength(1));
    expect(email.sent.first.to, 'cashlyn@manis.test');

    final notifications = await store.listNotifications();
    final ownerNotif = notifications.firstWhere(
      (n) => n.channel == NotificationChannel.email,
    );
    expect(ownerNotif.sentAt, isNotNull);
    expect(ownerNotif.delivered, isTrue);
  });

  test(
    'Low-stock alert is cycle-deduplicated and resets when restocked',
    () async {
      // Drop inv-top-coat to quantity == reorderLevel (3 <= 3)
      var invRes = await http.post(
        baseUrl.resolve('/api/v1/inventory'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'item_id': 'inv-top-coat',
          'name': 'No-Wipe Top Coat',
          'unit': 'bottle',
          'quantity': 3,
          'reorder_level': 3,
        }),
      );
      expect(invRes.statusCode, 200);

      // Cycle 1: dispatches 1 low_stock alert
      var runRes = await http.post(
        baseUrl.resolve('/api/v1/jobs/run-notifications'),
      );
      expect(jsonDecode(runRes.body)['low_stock_alerts_dispatched'], 1);
      expect(push.sent, hasLength(1));

      // Cycle 2 while still low: 0 alerts (deduplicated)
      runRes = await http.post(
        baseUrl.resolve('/api/v1/jobs/run-notifications'),
      );
      expect(jsonDecode(runRes.body)['low_stock_alerts_dispatched'], 0);
      expect(push.sent, hasLength(1));

      // Restock above reorder_level (6 > 3) -> clears low_stock_alert_sent
      invRes = await http.post(
        baseUrl.resolve('/api/v1/inventory'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'item_id': 'inv-top-coat',
          'name': 'No-Wipe Top Coat',
          'unit': 'bottle',
          'quantity': 6,
          'reorder_level': 3,
        }),
      );
      expect(jsonDecode(invRes.body)['item']['low_stock_alert_sent'], isFalse);

      // Drop below reorder_level again -> triggers a fresh alert
      await http.post(
        baseUrl.resolve('/api/v1/inventory'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'item_id': 'inv-top-coat',
          'name': 'No-Wipe Top Coat',
          'unit': 'bottle',
          'quantity': 2,
          'reorder_level': 3,
        }),
      );
      runRes = await http.post(
        baseUrl.resolve('/api/v1/jobs/run-notifications'),
      );
      expect(jsonDecode(runRes.body)['low_stock_alerts_dispatched'], 1);
      expect(push.sent, hasLength(2));
    },
  );
}
