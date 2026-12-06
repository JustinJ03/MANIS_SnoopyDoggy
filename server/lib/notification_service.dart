import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

import 'models.dart';
import 'store.dart';
import 'whatsapp_bridge.dart';

class PushMessage {
  const PushMessage({
    required this.title,
    required this.body,
    this.data = const {},
  });

  final String title;
  final String body;
  final Map<String, String> data;
}

class EmailMessage {
  const EmailMessage({
    required this.to,
    required this.subject,
    required this.body,
  });

  final String to;
  final String subject;
  final String body;
}

abstract interface class PushNotificationClient {
  Future<void> sendPush(PushMessage message);
}

abstract interface class EmailFallbackClient {
  Future<void> sendEmail(EmailMessage message);
}

/// Sends FCM/APNs push notifications to an HTTP push endpoint.
class HttpPushNotificationClient implements PushNotificationClient {
  HttpPushNotificationClient({
    required this.endpointUrl,
    required this.deviceToken,
    this.serverKey,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String endpointUrl;
  final String deviceToken;
  final String? serverKey;
  final http.Client _client;

  @override
  Future<void> sendPush(PushMessage message) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (serverKey != null && serverKey!.isNotEmpty)
        'Authorization': 'Bearer $serverKey',
    };
    final res = await _client.post(
      Uri.parse(endpointUrl),
      headers: headers,
      body: jsonEncode({
        'token': deviceToken,
        'title': message.title,
        'body': message.body,
        'data': message.data,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Push delivery failed (${res.statusCode}): ${res.body}');
    }
  }
}

class RecordingPushNotificationClient implements PushNotificationClient {
  RecordingPushNotificationClient({this.shouldFail = false});

  bool shouldFail;
  final List<PushMessage> sent = [];

  @override
  Future<void> sendPush(PushMessage message) async {
    if (shouldFail) {
      throw Exception('Simulated push transport failure');
    }
    sent.add(message);
  }
}

/// Sends SMTP email fallback notifications via `package:mailer`.
class SmtpEmailFallbackClient implements EmailFallbackClient {
  SmtpEmailFallbackClient({
    required this.host,
    required this.port,
    required this.username,
    required this.password,
    required this.fromEmail,
    this.ssl = false,
  });

  final String host;
  final int port;
  final String username;
  final String password;
  final String fromEmail;
  final bool ssl;

  @override
  Future<void> sendEmail(EmailMessage message) async {
    final server = SmtpServer(
      host,
      port: port,
      username: username,
      password: password,
      ssl: ssl,
    );
    final mail = Message()
      ..from = Address(fromEmail, 'MANIS Salon')
      ..recipients.add(message.to)
      ..subject = message.subject
      ..text = message.body;
    await send(mail, server);
  }
}

class RecordingEmailFallbackClient implements EmailFallbackClient {
  final List<EmailMessage> sent = [];

  @override
  Future<void> sendEmail(EmailMessage message) async {
    sent.add(message);
  }
}

class NotificationCycleResult {
  const NotificationCycleResult({
    required this.remindersDispatched,
    required this.lowStockAlertsDispatched,
    required this.lowStockFlagsCleared,
  });

  final int remindersDispatched;
  final int lowStockAlertsDispatched;
  final int lowStockFlagsCleared;

  Map<String, Object?> toJson() => {
    'reminders_dispatched': remindersDispatched,
    'low_stock_alerts_dispatched': lowStockAlertsDispatched,
    'low_stock_flags_cleared': lowStockFlagsCleared,
  };
}

/// Periodic 15-minute scheduler for 24h appointment reminders & low-stock alerts.
class NotificationSchedulerService {
  NotificationSchedulerService({
    required this.store,
    required this.whatsappOutbound,
    required this.pushClient,
    required this.emailClient,
    this.ownerEmail = 'owner@manis.local',
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final BookingStore store;
  final WhatsAppOutboundClient whatsappOutbound;
  final PushNotificationClient pushClient;
  final EmailFallbackClient emailClient;
  final String ownerEmail;
  final DateTime Function() _clock;

  static const Duration reminderWindow = Duration(hours: 24);
  static const Duration mytOffset = Duration(hours: 8);

  Future<NotificationCycleResult> runCycle() async {
    final reminders = await dispatchUpcomingAppointmentReminders();
    final stock = await checkLowStockAlerts();
    return NotificationCycleResult(
      remindersDispatched: reminders,
      lowStockAlertsDispatched: stock.alertsDispatched,
      lowStockFlagsCleared: stock.flagsCleared,
    );
  }

  /// FR-14, BR-11, NFR-04: Detect Confirmed bookings entering the 24h window.
  Future<int> dispatchUpcomingAppointmentReminders() async {
    final now = _clock().toUtc();
    final appointments = await store.listAppointments();
    var dispatched = 0;

    for (final apt in appointments) {
      if (apt.status != AppointmentStatus.confirmed) continue;
      final untilStart = apt.startAt.toUtc().difference(now);
      if (untilStart <= Duration.zero || untilStart > reminderWindow) continue;

      final customer = await store.findCustomerById(apt.customerId);
      final service = await store.findServiceById(apt.serviceId);
      final serviceName = service?.name ?? apt.serviceId;
      final mytStart = apt.startAt.toUtc().add(mytOffset);
      final timeLabel = mytStart.toIso8601String().substring(0, 16);

      // 1. Customer WhatsApp reminder (deduplicated via Notification.sentAt).
      if (customer != null && customer.whatsappPhone.isNotEmpty) {
        final alreadySentWa = await store.hasSentNotification(
          appointmentId: apt.appointmentId,
          type: NotificationType.reminder,
          channel: NotificationChannel.whatsapp,
        );
        if (!alreadySentWa) {
          final body =
              'Hi ${customer.name}, reminder: your $serviceName appointment '
              'is scheduled for $timeLabel MYT (within 24 hours).';
          try {
            await whatsappOutbound.sendMessage(
              OutboundMessage(toPhone: customer.whatsappPhone, body: body),
            );
            await store.insertNotification(
              NotificationRecord(
                notificationId: '',
                customerId: customer.customerId,
                appointmentId: apt.appointmentId,
                type: NotificationType.reminder,
                channel: NotificationChannel.whatsapp,
                scheduledAt: now,
                sentAt: now,
                recipient: customer.whatsappPhone,
                body: body,
                delivered: true,
              ),
            );
            dispatched++;
          } catch (e) {
            await store.insertNotification(
              NotificationRecord(
                notificationId: '',
                customerId: customer.customerId,
                appointmentId: apt.appointmentId,
                type: NotificationType.reminder,
                channel: NotificationChannel.whatsapp,
                scheduledAt: now,
                recipient: customer.whatsappPhone,
                body: body,
                delivered: false,
                error: e.toString(),
              ),
            );
          }
        }
      }

      // 2. Owner push notification with SMTP email fallback (deduplicated).
      final alreadySentPush = await store.hasSentNotification(
        appointmentId: apt.appointmentId,
        type: NotificationType.reminder,
        channel: NotificationChannel.push,
      );
      final alreadySentEmail = await store.hasSentNotification(
        appointmentId: apt.appointmentId,
        type: NotificationType.reminder,
        channel: NotificationChannel.email,
      );
      if (!alreadySentPush && !alreadySentEmail) {
        final title = 'Upcoming appointment in <24h';
        final customerName = customer?.name ?? apt.customerId;
        final body = '$customerName · $serviceName at $timeLabel MYT';
        final sent = await _dispatchOwnerPushWithEmailFallback(
          type: NotificationType.reminder,
          title: title,
          body: body,
          now: now,
          customerId: apt.customerId,
          appointmentId: apt.appointmentId,
          data: {'appointment_id': apt.appointmentId},
        );
        if (sent) dispatched++;
      }
    }

    return dispatched;
  }

  /// FR-08, BR-13: Cycle-deduplicated low-stock alerts; resets when restocked.
  Future<({int alertsDispatched, int flagsCleared})>
  checkLowStockAlerts() async {
    final now = _clock().toUtc();
    final items = await store.listInventoryItems();
    var alertsDispatched = 0;
    var flagsCleared = 0;

    for (final item in items) {
      if (!item.isLowStock) {
        if (item.lowStockAlertSent) {
          await store.upsertInventoryItem(
            item.copyWith(lowStockAlertSent: false),
          );
          flagsCleared++;
        }
        continue;
      }

      if (item.lowStockAlertSent) continue;

      final title = 'Low stock: ${item.name}';
      final body =
          '${item.name} is at ${item.quantity} ${item.unit} '
          '(reorder level: ${item.reorderLevel}).';
      final sent = await _dispatchOwnerPushWithEmailFallback(
        type: NotificationType.lowStock,
        title: title,
        body: body,
        now: now,
        itemId: item.itemId,
        data: {'item_id': item.itemId},
      );
      if (sent) {
        await store.upsertInventoryItem(item.copyWith(lowStockAlertSent: true));
        alertsDispatched++;
      }
    }

    return (alertsDispatched: alertsDispatched, flagsCleared: flagsCleared);
  }

  Future<bool> _dispatchOwnerPushWithEmailFallback({
    required NotificationType type,
    required String title,
    required String body,
    required DateTime now,
    String? customerId,
    String? appointmentId,
    String? itemId,
    Map<String, String> data = const {},
  }) async {
    try {
      await pushClient.sendPush(
        PushMessage(title: title, body: body, data: data),
      );
      await store.insertNotification(
        NotificationRecord(
          notificationId: '',
          customerId: customerId,
          appointmentId: appointmentId,
          itemId: itemId,
          type: type,
          channel: NotificationChannel.push,
          scheduledAt: now,
          sentAt: now,
          recipient: 'owner',
          body: '$title — $body',
          delivered: true,
        ),
      );
      return true;
    } catch (pushError) {
      try {
        await emailClient.sendEmail(
          EmailMessage(to: ownerEmail, subject: title, body: body),
        );
        await store.insertNotification(
          NotificationRecord(
            notificationId: '',
            customerId: customerId,
            appointmentId: appointmentId,
            itemId: itemId,
            type: type,
            channel: NotificationChannel.email,
            scheduledAt: now,
            sentAt: now,
            recipient: ownerEmail,
            body: '$title — $body',
            delivered: true,
            error: 'Push failed, fell back to email: $pushError',
          ),
        );
        return true;
      } catch (emailError) {
        await store.insertNotification(
          NotificationRecord(
            notificationId: '',
            customerId: customerId,
            appointmentId: appointmentId,
            itemId: itemId,
            type: type,
            channel: NotificationChannel.email,
            scheduledAt: now,
            recipient: ownerEmail,
            body: '$title — $body',
            delivered: false,
            error: 'Push: $pushError | Email: $emailError',
          ),
        );
        return false;
      }
    }
  }
}
