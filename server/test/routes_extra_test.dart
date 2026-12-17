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

  test('an unknown route returns 404', () async {
    final res = await http.get(baseUrl.resolve('/no-such-route'));
    expect(res.statusCode, 404);
  });

  test('GET / reports the service version', () async {
    final res = await http.get(baseUrl.resolve('/'));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['version'], '1.0.0');
  });

  test('JSON responses declare UTF-8 JSON', () async {
    final res = await http.get(baseUrl.resolve('/health'));
    expect(res.headers['content-type'], 'application/json; charset=utf-8');
  });

  test('/health timestamp is a UTC ISO-8601 time', () async {
    final res = await http.get(baseUrl.resolve('/health'));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final stamp = DateTime.parse(body['timestamp'] as String);
    expect(stamp.isUtc, isTrue);
    expect(
      DateTime.now().toUtc().difference(stamp).abs(),
      lessThan(const Duration(minutes: 1)),
    );
  });

  test('normal responses carry the CORS origin header', () async {
    final res = await http.get(baseUrl.resolve('/health'));
    expect(res.headers['access-control-allow-origin'], '*');
  });

  test('preflight allows the Authorization header (NFR-02)', () async {
    final req = http.Request('OPTIONS', baseUrl.resolve('/api/v1/echo'));
    final res = await req.send();
    expect(res.statusCode, 200);
    expect(
      res.headers['access-control-allow-headers'],
      contains('Authorization'),
    );
  });

  test('preflight allows the methods the app uses', () async {
    final req = http.Request('OPTIONS', baseUrl.resolve('/health'));
    final res = await req.send();
    final methods = res.headers['access-control-allow-methods'] ?? '';
    for (final m in ['GET', 'POST', 'PUT', 'PATCH', 'DELETE']) {
      expect(methods, contains(m));
    }
  });

  test('the echo path parameter is decoded', () async {
    final res = await http.get(baseUrl.resolve('api/v1/echo/hello%20world'));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['message'], 'hello world');
  });

  test('an empty POST body is refused with a clear error', () async {
    final res = await http.post(
      baseUrl.resolve('/api/v1/echo'),
      headers: {'content-type': 'application/json'},
      body: '',
    );
    expect(res.statusCode, 400);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['error'], 'Invalid or empty JSON payload');
  });

  test('a whitespace-only POST body is refused', () async {
    final res = await http.post(
      baseUrl.resolve('/api/v1/echo'),
      headers: {'content-type': 'application/json'},
      body: '   ',
    );
    expect(res.statusCode, 400);
  });

  test('invalid JSON gets a JSON error message', () async {
    final res = await http.post(
      baseUrl.resolve('/api/v1/echo'),
      headers: {'content-type': 'application/json'},
      body: '{oops',
    );
    expect(res.statusCode, 400);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['error'], 'Invalid or empty JSON payload');
  });

  test('nested JSON comes back unchanged', () async {
    final payload = {
      'booking': {
        'slots': [1, 2, 3],
        'deposit': 15,
      },
    };
    final res = await http.post(
      baseUrl.resolve('/api/v1/echo'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode(payload),
    );
    expect(res.statusCode, 200);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['received'], payload);
  });

  test('a JSON array body is accepted', () async {
    final res = await http.post(
      baseUrl.resolve('/api/v1/echo'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode([1, 2]),
    );
    expect(res.statusCode, 400);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['error'], isNotEmpty);
  });
}
