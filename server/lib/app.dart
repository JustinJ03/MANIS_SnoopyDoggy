import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'booking_service.dart';
import 'expiry_service.dart';
import 'models.dart';
import 'notification_service.dart';
import 'slot_engine.dart';
import 'store.dart';
import 'whatsapp_bridge.dart';

/// Shared container for server dependencies (injectable for tests).
class ServerDependencies {
  ServerDependencies({
    BookingStore? store,
    WhatsAppOutboundClient? outbound,
    PushNotificationClient? pushClient,
    EmailFallbackClient? emailClient,
    String ownerEmail = 'owner@manis.local',
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now,
       store = store ?? InMemoryBookingStore(),
       outbound = outbound ?? RecordingWhatsAppOutboundClient(),
       pushClient = pushClient ?? RecordingPushNotificationClient(),
       emailClient = emailClient ?? RecordingEmailFallbackClient() {
    engine = SlotAvailabilityEngine(this.store, clock: this.clock);
    bookingService = BookingService(this.store, engine, clock: this.clock);
    expiryService = AppointmentExpiryService(this.store, clock: this.clock);
    whatsappBridge = WhatsAppBridgeService(
      store: this.store,
      engine: engine,
      bookingService: bookingService,
      outbound: this.outbound,
      clock: this.clock,
    );
    notificationService = NotificationSchedulerService(
      store: this.store,
      whatsappOutbound: this.outbound,
      pushClient: this.pushClient,
      emailClient: this.emailClient,
      ownerEmail: ownerEmail,
      clock: this.clock,
    );
  }

  final DateTime Function() clock;
  final BookingStore store;
  final WhatsAppOutboundClient outbound;
  final PushNotificationClient pushClient;
  final EmailFallbackClient emailClient;
  late final SlotAvailabilityEngine engine;
  late final BookingService bookingService;
  late final AppointmentExpiryService expiryService;
  late final WhatsAppBridgeService whatsappBridge;
  late final NotificationSchedulerService notificationService;
}

/// Builds the root Shelf [Handler] with logging, CORS, and all booking/WhatsApp routes.
Handler createAppHandler({ServerDependencies? deps}) {
  final d = deps ?? ServerDependencies();

  final router = Router()
    ..get('/', _rootHandler)
    ..get('/health', _healthHandler)
    ..get('/api/v1/echo/<message>', _echoParamHandler)
    ..post('/api/v1/echo', _echoBodyHandler)
    // WA-01: WhatsApp Channel Bridge
    ..get('/api/v1/whatsapp/session', (_) {
      return _jsonResponse(200, d.whatsappBridge.session.toJson());
    })
    ..post('/api/v1/whatsapp/webhook', (req) => _whatsappWebhookHandler(req, d))
    ..post('/api/v1/whatsapp/send', (req) => _whatsappSendHandler(req, d))
    // FR-03, FR-05, BR-15: Read Queries
    ..get('/api/v1/services', (_) async {
      final services = await d.store.listActiveServices();
      return _jsonResponse(200, {
        'services': [for (final s in services) s.toJson()],
      });
    })
    ..get('/api/v1/designs', (req) async {
      final serviceId = req.url.queryParameters['service_id'];
      final designs = await d.store.listPublicDesigns(serviceId: serviceId);
      return _jsonResponse(200, {
        'designs': [for (final item in designs) item.toJson()],
      });
    })
    ..get('/api/v1/availability', (req) => _availabilityHandler(req, d))
    // FR-01, FR-04, BR-04..08, BR-14: Customer & Booking Mutations
    ..post('/api/v1/customers/upsert', (req) => _upsertCustomerHandler(req, d))
    ..get('/api/v1/bookings', (req) => _lookupBookingsHandler(req, d))
    ..post('/api/v1/bookings', (req) => _createBookingHandler(req, d))
    ..post(
      '/api/v1/bookings/<id>/approve',
      (req, id) => _approveBookingHandler(id, d),
    )
    ..post(
      '/api/v1/bookings/<id>/cancel',
      (req, id) => _cancelBookingHandler(req, id, d),
    )
    ..post(
      '/api/v1/bookings/<id>/reschedule',
      (req, id) => _rescheduleBookingHandler(req, id, d),
    )
    ..post('/api/v1/jobs/expire-unpaid', (_) async {
      final expired = await d.expiryService.expireUnpaidBookings();
      return _jsonResponse(200, {
        'expired_count': expired.length,
        'expired': [for (final a in expired) a.toJson()],
      });
    })
    // FR-08, FR-14, BR-11, BR-13, NFR-04: Inventory, Notifications & Scheduler
    ..get('/api/v1/inventory', (_) async {
      final items = await d.store.listInventoryItems();
      return _jsonResponse(200, {
        'items': [for (final item in items) item.toJson()],
      });
    })
    ..post('/api/v1/inventory', (req) => _upsertInventoryHandler(req, d))
    ..get('/api/v1/notifications', (_) async {
      final list = await d.store.listNotifications();
      return _jsonResponse(200, {
        'notifications': [for (final n in list) n.toJson()],
      });
    })
    ..post('/api/v1/jobs/run-notifications', (_) async {
      final result = await d.notificationService.runCycle();
      return _jsonResponse(200, result.toJson());
    });

  return const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_corsMiddleware())
      .addHandler(router.call);
}

Response _rootHandler(Request request) {
  return _jsonResponse(200, {
    'service': 'manis_server',
    'status': 'running',
    'version': '1.0.0',
  });
}

Response _healthHandler(Request request) {
  return _jsonResponse(200, {
    'status': 'ok',
    'timestamp': DateTime.now().toUtc().toIso8601String(),
  });
}

Response _echoParamHandler(Request request, String message) {
  return _jsonResponse(200, {'message': Uri.decodeComponent(message)});
}

Future<Response> _echoBodyHandler(Request request) async {
  final decoded = await _readJsonObject(request);
  if (decoded == null) {
    return _jsonResponse(400, {'error': 'Invalid or empty JSON payload'});
  }
  return _jsonResponse(200, {'received': decoded});
}

Future<Response> _whatsappWebhookHandler(
  Request request,
  ServerDependencies d,
) async {
  final body = await _readJsonObject(request);
  if (body == null) {
    return _jsonResponse(400, {'error': 'Invalid JSON payload'});
  }

  final phone = (body['whatsapp_phone'] ?? body['from'] ?? '')
      .toString()
      .trim();
  final name = (body['name'] ?? body['sender_name'] ?? '').toString().trim();
  final text = (body['text'] ?? body['message'] ?? '').toString();
  final deviceId = body['linked_device_id']?.toString();

  if (phone.isEmpty || text.isEmpty) {
    return _jsonResponse(400, {
      'error':
          'Both whatsapp_phone (or from) and text (or message) are required.',
    });
  }

  final result = await d.whatsappBridge.handleIncoming(
    whatsappPhone: phone,
    senderName: name.isEmpty ? phone : name,
    text: text,
    linkedDeviceId: deviceId,
  );
  return _jsonResponse(200, result);
}

Future<Response> _whatsappSendHandler(
  Request request,
  ServerDependencies d,
) async {
  final body = await _readJsonObject(request);
  if (body == null) {
    return _jsonResponse(400, {'error': 'Invalid JSON payload'});
  }
  final to = (body['to'] ?? '').toString().trim();
  final text = (body['body'] ?? '').toString();
  final rawOptions = body['menu_options'];
  final menuOptions = rawOptions is List
      ? [for (final item in rawOptions) item.toString()]
      : const <String>[];

  if (to.isEmpty || text.isEmpty) {
    return _jsonResponse(400, {'error': '"to" and "body" are required.'});
  }

  final msg = OutboundMessage(
    toPhone: to,
    body: text,
    menuOptions: menuOptions,
  );
  await d.outbound.sendMessage(msg);
  return _jsonResponse(200, {'sent': true, 'message': msg.toJson()});
}

Future<Response> _availabilityHandler(
  Request request,
  ServerDependencies d,
) async {
  final dateStr = request.url.queryParameters['date'] ?? '';
  final serviceId = request.url.queryParameters['service_id'] ?? '';

  final mytDate = SlotAvailabilityEngine.parseMytDate(dateStr);
  if (mytDate == null) {
    return _jsonResponse(400, {
      'error': 'Query parameter "date" must be YYYY-MM-DD (UTC+8).',
    });
  }
  if (serviceId.isEmpty) {
    return _jsonResponse(400, {
      'error': 'Query parameter "service_id" is required.',
    });
  }

  final service = await d.store.findServiceById(serviceId);
  if (service == null || !service.isActive) {
    return _jsonResponse(404, {'error': 'Active service not found.'});
  }

  final slots = await d.engine.getAvailableSlots(
    mytDate: mytDate,
    service: service,
  );
  return _jsonResponse(200, {
    'date_myt': dateStr,
    'service_id': service.serviceId,
    'duration_max': service.durationMax,
    'slots': [for (final s in slots) s.toJson()],
  });
}

Future<Response> _upsertCustomerHandler(
  Request request,
  ServerDependencies d,
) async {
  final body = await _readJsonObject(request);
  if (body == null) {
    return _jsonResponse(400, {'error': 'Invalid JSON payload'});
  }
  final phone = (body['whatsapp_phone'] ?? '').toString().trim();
  final name = (body['name'] ?? '').toString().trim();
  final nailShape = body['preferred_nail_shape']?.toString();

  if (phone.isEmpty) {
    return _jsonResponse(400, {'error': '"whatsapp_phone" is required.'});
  }

  final customer = await d.store.upsertCustomerByPhone(
    whatsappPhone: phone,
    name: name.isEmpty ? phone : name,
    preferredNailShape: nailShape,
  );
  // BR-14: Strictly omits allergy_alert and treatment_notes.
  return _jsonResponse(200, {'customer': customer.toBotSafeJson()});
}

Future<Response> _lookupBookingsHandler(
  Request request,
  ServerDependencies d,
) async {
  final phone = (request.url.queryParameters['whatsapp_phone'] ?? '').trim();
  if (phone.isEmpty) {
    return _jsonResponse(400, {
      'error': 'Query parameter "whatsapp_phone" is required.',
    });
  }

  final result = await d.bookingService.lookupByPhone(phone);
  return _jsonResponse(200, {
    'customer': result.customer?.toBotSafeJson(),
    'appointments': [for (final a in result.appointments) a.toJson()],
  });
}

Future<Response> _createBookingHandler(
  Request request,
  ServerDependencies d,
) async {
  final body = await _readJsonObject(request);
  if (body == null) {
    return _jsonResponse(400, {'error': 'Invalid JSON payload'});
  }

  final phone = (body['whatsapp_phone'] ?? '').toString().trim();
  final name = (body['name'] ?? '').toString().trim();
  final serviceId = (body['service_id'] ?? '').toString().trim();
  final designId = body['design_id']?.toString().trim();
  final nailShape = body['preferred_nail_shape']?.toString().trim();
  final startAtRaw = (body['start_at'] ?? '').toString().trim();

  if (phone.isEmpty || serviceId.isEmpty || startAtRaw.isEmpty) {
    return _jsonResponse(400, {
      'error': '"whatsapp_phone", "service_id", and "start_at" are required.',
    });
  }

  final startAt = DateTime.tryParse(startAtRaw)?.toUtc();
  if (startAt == null) {
    return _jsonResponse(400, {
      'error': '"start_at" must be a valid ISO-8601 timestamp.',
    });
  }

  try {
    final apt = await d.bookingService.createPendingBooking(
      whatsappPhone: phone,
      customerName: name.isEmpty ? phone : name,
      serviceId: serviceId,
      designId: designId,
      preferredNailShape: nailShape,
      startAtUtc: startAt,
    );
    return _jsonResponse(201, {'appointment': apt.toJson()});
  } on BookingValidationException catch (e) {
    return _jsonResponse(400, {'error': e.message});
  }
}

Future<Response> _approveBookingHandler(String id, ServerDependencies d) async {
  try {
    final apt = await d.bookingService.approveBooking(id);
    return _jsonResponse(200, {'appointment': apt.toJson()});
  } on BookingNotFoundException catch (e) {
    return _jsonResponse(404, {'error': e.message});
  } on BookingValidationException catch (e) {
    return _jsonResponse(400, {'error': e.message});
  }
}

Future<Response> _cancelBookingHandler(
  Request request,
  String id,
  ServerDependencies d,
) async {
  final body = await _readOptionalJsonObject(request);
  final reason = body?['reason']?.toString();
  try {
    final result = await d.bookingService.cancelBooking(id, reason: reason);
    return _jsonResponse(200, result.toJson());
  } on BookingNotFoundException catch (e) {
    return _jsonResponse(404, {'error': e.message});
  } on BookingValidationException catch (e) {
    return _jsonResponse(400, {'error': e.message});
  }
}

Future<Response> _rescheduleBookingHandler(
  Request request,
  String id,
  ServerDependencies d,
) async {
  final body = await _readOptionalJsonObject(request);
  final note = body?['note']?.toString();
  try {
    final result = await d.bookingService.escalateReschedule(id, note: note);
    return _jsonResponse(200, result.toJson());
  } on BookingNotFoundException catch (e) {
    return _jsonResponse(404, {'error': e.message});
  } on BookingValidationException catch (e) {
    return _jsonResponse(400, {'error': e.message});
  }
}

Future<Response> _upsertInventoryHandler(
  Request request,
  ServerDependencies d,
) async {
  final body = await _readJsonObject(request);
  if (body == null) {
    return _jsonResponse(400, {'error': 'Invalid JSON payload'});
  }
  final itemId = (body['item_id'] ?? '').toString().trim();
  final name = (body['name'] ?? '').toString().trim();
  final unit = (body['unit'] ?? '').toString().trim();
  final quantity = int.tryParse((body['quantity'] ?? '').toString());
  final reorderLevel = int.tryParse((body['reorder_level'] ?? '').toString());

  if (name.isEmpty ||
      unit.isEmpty ||
      quantity == null ||
      reorderLevel == null) {
    return _jsonResponse(400, {
      'error': '"name", "unit", "quantity", and "reorder_level" are required.',
    });
  }
  if (quantity < 0 || reorderLevel < 0) {
    return _jsonResponse(400, {
      'error': '"quantity" and "reorder_level" must be >= 0.',
    });
  }

  final saved = await d.store.upsertInventoryItem(
    InventoryItem(
      itemId: itemId,
      name: name,
      unit: unit,
      quantity: quantity,
      reorderLevel: reorderLevel,
    ),
  );
  return _jsonResponse(200, {'item': saved.toJson()});
}

Future<Map<String, Object?>?> _readJsonObject(Request request) async {
  final body = await request.readAsString();
  if (body.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, Object?>) return decoded;
    if (decoded is Map) return Map<String, Object?>.from(decoded);
    return null;
  } on FormatException {
    return null;
  }
}

Future<Map<String, Object?>?> _readOptionalJsonObject(Request request) async {
  final body = await request.readAsString();
  if (body.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map) return Map<String, Object?>.from(decoded);
    return null;
  } on FormatException {
    return null;
  }
}

Response _jsonResponse(int statusCode, Map<String, Object?> data) {
  return Response(
    statusCode,
    body: jsonEncode(data),
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

Middleware _corsMiddleware() {
  const corsHeaders = {
    'access-control-allow-origin': '*',
    'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    'access-control-allow-headers': 'Origin, Content-Type, Accept, Authorization, ngrok-skip-browser-warning',
  };

  return (Handler innerHandler) {
    return (Request request) async {
      if (request.method == 'OPTIONS') {
        return Response.ok('', headers: corsHeaders);
      }
      final response = await innerHandler(request);
      return response.change(headers: corsHeaders);
    };
  };
}
