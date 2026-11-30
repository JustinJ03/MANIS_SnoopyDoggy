import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:manis_server/app.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  late Uri baseUrl;

  setUp(() async {
    server = await shelf_io.serve(
      createAppHandler(),
      InternetAddress.loopbackIPv4,
      0,
    );
    baseUrl = Uri.parse('http://127.0.0.1:${server.port}');
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('GET / returns service metadata', () async {
    final res = await http.get(baseUrl.resolve('/'));
    expect(res.statusCode, 200);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['service'], 'manis_server');
    expect(body['status'], 'running');
  });

  test('GET /health returns ok', () async {
    final res = await http.get(baseUrl.resolve('/health'));
    expect(res.statusCode, 200);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['status'], 'ok');
    expect(body['timestamp'], isA<String>());
  });

  test('GET /api/v1/echo/<message> echoes path parameter', () async {
    final res = await http.get(baseUrl.resolve('/api/v1/echo/hello-shelf'));
    expect(res.statusCode, 200);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['message'], 'hello-shelf');
  });

  test('POST /api/v1/echo echoes JSON body and rejects invalid JSON', () async {
    final okRes = await http.post(
      baseUrl.resolve('/api/v1/echo'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'ping': 'pong'}),
    );
    expect(okRes.statusCode, 200);
    expect(jsonDecode(okRes.body), {
      'received': {'ping': 'pong'},
    });

    final badRes = await http.post(
      baseUrl.resolve('/api/v1/echo'),
      headers: {'content-type': 'application/json'},
      body: '{not-json',
    );
    expect(badRes.statusCode, 400);
  });

  test('OPTIONS preflight returns CORS headers', () async {
    final req = http.Request('OPTIONS', baseUrl.resolve('/health'));
    final streamed = await req.send();
    expect(streamed.statusCode, 200);
    expect(streamed.headers['access-control-allow-origin'], '*');
  });
}
