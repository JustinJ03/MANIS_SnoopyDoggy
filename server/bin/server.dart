import 'dart:io';

import 'package:manis_server/app.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main() async {
  final host = Platform.environment['HOST'] ?? '0.0.0.0';
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;

  final server = await shelf_io.serve(createAppHandler(), host, port);
  server.autoCompress = true;

  stdout.writeln('Listening on http://${server.address.host}:${server.port}');

  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('Received ${signal.name}, shutting down...');
    await server.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
