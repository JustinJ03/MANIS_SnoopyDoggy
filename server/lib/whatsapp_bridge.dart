import 'dart:convert';

import 'package:http/http.dart' as http;

import 'booking_service.dart';
import 'slot_engine.dart';
import 'store.dart';

class OutboundMessage {
  const OutboundMessage({
    required this.toPhone,
    required this.body,
    this.menuOptions = const [],
  });

  final String toPhone;
  final String body;
  final List<String> menuOptions;

  Map<String, Object?> toJson() => {
    'to': toPhone,
    'body': body,
    if (menuOptions.isNotEmpty) 'menu_options': menuOptions,
  };
}

/// Outbound transport for sending WhatsApp messages/menus via the linked-device bridge.
abstract interface class WhatsAppOutboundClient {
  Future<void> sendMessage(OutboundMessage message);
}

class HttpWhatsAppOutboundClient implements WhatsAppOutboundClient {
  HttpWhatsAppOutboundClient({
    required this.bridgeUrl,
    this.apiToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String bridgeUrl;
  final String? apiToken;
  final http.Client _client;

  @override
  Future<void> sendMessage(OutboundMessage message) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (apiToken != null && apiToken!.isNotEmpty)
        'Authorization': 'Bearer $apiToken',
    };
    final res = await _client.post(
      Uri.parse('$bridgeUrl/messages'),
      headers: headers,
      body: jsonEncode(message.toJson()),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('WhatsApp bridge send failed (${res.statusCode})');
    }
  }
}

class RecordingWhatsAppOutboundClient implements WhatsAppOutboundClient {
  final List<OutboundMessage> sent = [];

  @override
  Future<void> sendMessage(OutboundMessage message) async {
    sent.add(message);
  }
}

class WhatsAppSessionState {
  WhatsAppSessionState({
    this.connected = true,
    this.linkedDeviceId = 'wa-web-linked-default',
    this.lastInboundAt,
  });

  bool connected;
  String linkedDeviceId;
  DateTime? lastInboundAt;

  Map<String, Object?> toJson() => {
    'connected': connected,
    'linked_device_id': linkedDeviceId,
    'last_inbound_at': lastInboundAt?.toUtc().toIso8601String(),
  };
}

/// WA-01: Filters `-bot` messages from WhatsApp Web and runs deterministic booking commands.
class WhatsAppBridgeService {
  WhatsAppBridgeService({
    required this.store,
    required this.engine,
    required this.bookingService,
    required this.outbound,
    WhatsAppSessionState? session,
    DateTime Function()? clock,
  }) : session = session ?? WhatsAppSessionState(),
       _clock = clock ?? DateTime.now;

  final BookingStore store;
  final SlotAvailabilityEngine engine;
  final BookingService bookingService;
  final WhatsAppOutboundClient outbound;
  final WhatsAppSessionState session;
  final DateTime Function() _clock;

  static bool isBotCommand(String text) {
    final trimmed = text.trimLeft().toLowerCase();
    return trimmed == '-bot' ||
        trimmed.startsWith('-bot ') ||
        trimmed.startsWith('-bot\n');
  }

  Future<Map<String, Object?>> handleIncoming({
    required String whatsappPhone,
    required String senderName,
    required String text,
    String? linkedDeviceId,
  }) async {
    session.lastInboundAt = _clock().toUtc();
    if (linkedDeviceId != null && linkedDeviceId.isNotEmpty) {
      session.linkedDeviceId = linkedDeviceId;
    }

    if (!isBotCommand(text)) {
      return {'ignored': true, 'reason': 'missing_bot_prefix'};
    }

    final commandText = text.trim().substring(4).trim();
    final parts = commandText.isEmpty
        ? <String>[]
        : commandText.split(RegExp(r'\s+'));
    final action = parts.isEmpty ? 'menu' : parts.first.toLowerCase();

    final OutboundMessage reply;
    switch (action) {
      case 'menu':
      case 'help':
        reply = _menuMessage(whatsappPhone);
      case 'services':
        reply = await _servicesMessage(whatsappPhone);
      case 'slots':
        reply = await _slotsMessage(whatsappPhone, parts.skip(1).toList());
      case 'book':
        reply = await _bookMessage(
          whatsappPhone,
          senderName,
          parts.skip(1).toList(),
        );
      case 'my':
      case 'bookings':
        reply = await _myBookingsMessage(whatsappPhone);
      case 'cancel':
        reply = await _cancelMessage(whatsappPhone, parts.skip(1).toList());
      case 'reschedule':
        reply = await _rescheduleMessage(whatsappPhone, parts.skip(1).toList());
      default:
        reply = OutboundMessage(
          toPhone: whatsappPhone,
          body: 'Unknown command "$action". Send "-bot menu" for options.',
          menuOptions: _defaultMenuOptions,
        );
    }

    await outbound.sendMessage(reply);
    return {'ignored': false, 'action': action, 'outbound': reply.toJson()};
  }

  static const _defaultMenuOptions = [
    '-bot services',
    '-bot slots <YYYY-MM-DD> <service_id>',
    '-bot book <YYYY-MM-DD> <HH:MM> <service_id> [design_id]',
    '-bot my',
    '-bot cancel <appointment_id>',
    '-bot reschedule <appointment_id> [note]',
  ];

  OutboundMessage _menuMessage(String phone) => OutboundMessage(
    toPhone: phone,
    body:
        'MANIS Booking Bot\n'
        'Reply with one of the commands below:',
    menuOptions: _defaultMenuOptions,
  );

  Future<OutboundMessage> _servicesMessage(String phone) async {
    final services = await store.listActiveServices();
    final designs = await store.listPublicDesigns();
    final buf = StringBuffer('Active Services:\n');
    for (final s in services) {
      buf.writeln(
        '- [${s.serviceId}] ${s.name} (${s.serviceType}) · RM${s.priceRm.toStringAsFixed(0)} · ${s.durationMax} min',
      );
    }
    if (designs.isNotEmpty) {
      buf.writeln('\nPublic Designs:');
      for (final d in designs) {
        buf.writeln('- [${d.designId}] ${d.title} (for ${d.serviceId})');
      }
    }
    return OutboundMessage(toPhone: phone, body: buf.toString().trimRight());
  }

  Future<OutboundMessage> _slotsMessage(String phone, List<String> args) async {
    if (args.length < 2) {
      return OutboundMessage(
        toPhone: phone,
        body: 'Usage: -bot slots <YYYY-MM-DD> <service_id>',
      );
    }
    final date = SlotAvailabilityEngine.parseMytDate(args[0]);
    if (date == null) {
      return OutboundMessage(
        toPhone: phone,
        body: 'Invalid date "${args[0]}". Use YYYY-MM-DD.',
      );
    }
    final service = await store.findServiceById(args[1]);
    if (service == null || !service.isActive) {
      return OutboundMessage(
        toPhone: phone,
        body: 'Active service "${args[1]}" not found.',
      );
    }
    final slots = await engine.getAvailableSlots(
      mytDate: date,
      service: service,
    );
    if (slots.isEmpty) {
      return OutboundMessage(
        toPhone: phone,
        body: 'No available slots on ${args[0]} for ${service.name}.',
      );
    }
    final times = slots
        .map((s) => '${s.toJson()['start_myt']}-${s.toJson()['end_myt']}')
        .join(', ');
    return OutboundMessage(
      toPhone: phone,
      body: 'Available MYT slots on ${args[0]} for ${service.name}: $times',
    );
  }

  Future<OutboundMessage> _bookMessage(
    String phone,
    String senderName,
    List<String> args,
  ) async {
    if (args.length < 3) {
      return OutboundMessage(
        toPhone: phone,
        body: 'Usage: -bot book <YYYY-MM-DD> <HH:MM> <service_id> [design_id]',
      );
    }
    final date = SlotAvailabilityEngine.parseMytDate(args[0]);
    final timeMatch = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(args[1]);
    if (date == null || timeMatch == null) {
      return OutboundMessage(
        toPhone: phone,
        body: 'Invalid date or time. Use YYYY-MM-DD HH:MM (24h MYT).',
      );
    }
    final hour = int.parse(timeMatch.group(1)!);
    final minute = int.parse(timeMatch.group(2)!);
    final startUtc = SlotAvailabilityEngine.mytToUtc(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );

    try {
      final apt = await bookingService.createPendingBooking(
        whatsappPhone: phone,
        customerName: senderName,
        serviceId: args[2],
        designId: args.length >= 4 ? args[3] : null,
        startAtUtc: startUtc,
      );
      return OutboundMessage(
        toPhone: phone,
        body:
            'Booking request [${apt.appointmentId}] created with status Pending. '
            'Your slot is held in the daily queue pending owner approval.',
      );
    } on BookingValidationException catch (e) {
      return OutboundMessage(toPhone: phone, body: e.message);
    }
  }

  Future<OutboundMessage> _myBookingsMessage(String phone) async {
    final result = await bookingService.lookupByPhone(phone);
    if (result.customer == null || result.appointments.isEmpty) {
      return OutboundMessage(
        toPhone: phone,
        body: 'No bookings found for $phone.',
      );
    }
    final buf = StringBuffer('Bookings for ${result.customer!.name}:\n');
    for (final a in result.appointments) {
      final mytStart = a.startAt.toUtc().add(const Duration(hours: 8));
      buf.writeln(
        '- [${a.appointmentId}] ${mytStart.toIso8601String().substring(0, 16)} MYT · ${a.status.label} · ${a.depositStatus.label}',
      );
    }
    return OutboundMessage(toPhone: phone, body: buf.toString().trimRight());
  }

  Future<OutboundMessage> _cancelMessage(
    String phone,
    List<String> args,
  ) async {
    if (args.isEmpty) {
      return OutboundMessage(
        toPhone: phone,
        body: 'Usage: -bot cancel <appointment_id>',
      );
    }
    try {
      final res = await bookingService.cancelBooking(args[0]);
      return OutboundMessage(
        toPhone: phone,
        body:
            'Appointment [${res.appointment.appointmentId}] cancelled. ${res.warning}',
      );
    } on BookingNotFoundException {
      return OutboundMessage(
        toPhone: phone,
        body: 'Appointment "${args[0]}" not found.',
      );
    } on BookingValidationException catch (e) {
      return OutboundMessage(toPhone: phone, body: e.message);
    }
  }

  Future<OutboundMessage> _rescheduleMessage(
    String phone,
    List<String> args,
  ) async {
    if (args.isEmpty) {
      return OutboundMessage(
        toPhone: phone,
        body: 'Usage: -bot reschedule <appointment_id> [preferred_note]',
      );
    }
    final note = args.length > 1 ? args.skip(1).join(' ') : null;
    try {
      final res = await bookingService.escalateReschedule(args[0], note: note);
      return OutboundMessage(
        toPhone: phone,
        body: '[${res.appointment.appointmentId}] ${res.message}',
      );
    } on BookingNotFoundException {
      return OutboundMessage(
        toPhone: phone,
        body: 'Appointment "${args[0]}" not found.',
      );
    } on BookingValidationException catch (e) {
      return OutboundMessage(toPhone: phone, body: e.message);
    }
  }
}
