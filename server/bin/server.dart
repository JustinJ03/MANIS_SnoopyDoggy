import 'dart:async';
import 'dart:io';

import 'package:manis_server/app.dart';
import 'package:manis_server/notification_service.dart';
import 'package:manis_server/whatsapp_bridge.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main() async {
  final env = Platform.environment;
  final host = env['HOST'] ?? '0.0.0.0';
  final port = int.tryParse(env['PORT'] ?? '') ?? 8080;
  final bridgeUrl = env['WHATSAPP_BRIDGE_URL'] ?? '';
  final bridgeToken = env['WHATSAPP_BRIDGE_TOKEN'];
  final pushEndpoint = env['PUSH_BRIDGE_URL'] ?? '';
  final pushToken = env['OWNER_PUSH_TOKEN'] ?? '';
  final pushKey = env['PUSH_SERVER_KEY'];
  final smtpHost = env['SMTP_HOST'] ?? '';
  final smtpPort = int.tryParse(env['SMTP_PORT'] ?? '') ?? 587;
  final smtpUser = env['SMTP_USER'] ?? '';
  final smtpPass = env['SMTP_PASS'] ?? '';
  final ownerEmail = env['OWNER_EMAIL'] ?? 'owner@manis.local';

  final deps = ServerDependencies(
    outbound: bridgeUrl.isNotEmpty
        ? HttpWhatsAppOutboundClient(
            bridgeUrl: bridgeUrl,
            apiToken: bridgeToken,
          )
        : RecordingWhatsAppOutboundClient(),
    pushClient: pushEndpoint.isNotEmpty && pushToken.isNotEmpty
        ? HttpPushNotificationClient(
            endpointUrl: pushEndpoint,
            deviceToken: pushToken,
            serverKey: pushKey,
          )
        : RecordingPushNotificationClient(),
    emailClient: smtpHost.isNotEmpty && smtpUser.isNotEmpty
        ? SmtpEmailFallbackClient(
            host: smtpHost,
            port: smtpPort,
            username: smtpUser,
            password: smtpPass,
            fromEmail: env['SMTP_FROM'] ?? smtpUser,
          )
        : RecordingEmailFallbackClient(),
    ownerEmail: ownerEmail,
  );

  final server = await shelf_io.serve(createAppHandler(deps: deps), host, port);
  server.autoCompress = true;

  // Run unpaid 24-hour expiry check and reminder/low-stock scheduler every 15 minutes.
  final periodicTimer = Timer.periodic(const Duration(minutes: 15), (_) async {
    final expired = await deps.expiryService.expireUnpaidBookings();
    if (expired.isNotEmpty) {
      stdout.writeln('Auto-cancelled ${expired.length} unpaid booking(s).');
    }
    final result = await deps.notificationService.runCycle();
    if (result.remindersDispatched > 0 ||
        result.lowStockAlertsDispatched > 0 ||
        result.lowStockFlagsCleared > 0) {
      stdout.writeln(
        'Scheduler cycle: ${result.remindersDispatched} reminder(s), '
        '${result.lowStockAlertsDispatched} low-stock alert(s), '
        '${result.lowStockFlagsCleared} flag(s) cleared.',
      );
    }
  });

  stdout.writeln('Listening on http://${server.address.host}:${server.port}');

  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('Received ${signal.name}, shutting down...');
    periodicTimer.cancel();
    await server.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
