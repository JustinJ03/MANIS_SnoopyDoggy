import 'dart:async';
import 'dart:io';

import 'package:manis_server/app.dart';
import 'package:manis_server/whatsapp_bridge.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main() async {
  final host = Platform.environment['HOST'] ?? '0.0.0.0';
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  final bridgeUrl = Platform.environment['WHATSAPP_BRIDGE_URL'] ?? '';
  final bridgeToken = Platform.environment['WHATSAPP_BRIDGE_TOKEN'];

  final deps = ServerDependencies(
    outbound: bridgeUrl.isNotEmpty
        ? HttpWhatsAppOutboundClient(
            bridgeUrl: bridgeUrl,
            apiToken: bridgeToken,
          )
        : RecordingWhatsAppOutboundClient(),
  );

  final server = await shelf_io.serve(createAppHandler(deps: deps), host, port);
  server.autoCompress = true;

  // Run unpaid 24-hour booking expiry check every 15 minutes.
  final expiryTimer = Timer.periodic(const Duration(minutes: 15), (_) async {
    final expired = await deps.expiryService.expireUnpaidBookings();
    if (expired.isNotEmpty) {
      stdout.writeln('Auto-cancelled ${expired.length} unpaid booking(s).');
    }
  });

  stdout.writeln('Listening on http://${server.address.host}:${server.port}');

  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('Received ${signal.name}, shutting down...');
    expiryTimer.cancel();
    await server.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
