import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/service.dart';
import '../repositories/repositories.dart';

/// HTTP client for the Dart Shelf backend, including the ngrok bypass header.
class ShelfApiClient {
  ShelfApiClient({required this.baseUrl, http.Client? client})
    : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  static const _headers = {
    'Content-Type': 'application/json',
    'ngrok-skip-browser-warning': 'true',
  };

  Future<dynamic> getAnyJson(String path) async {
    final res = await _client.get(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('GET $path failed (${res.statusCode}): ${res.body}');
    }
    return jsonDecode(res.body);
  }

  Future<Map<String, dynamic>> getJson(String path) async {
    final decoded = await getAnyJson(path);
    return decoded as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> postJson(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final res = await _client.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
      body: body == null ? null : jsonEncode(body),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('POST $path failed (${res.statusCode}): ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }
}

/// Reads active services from `GET /api/v1/services` on the Shelf server.
class ShelfServiceRepository implements ServiceRepository {
  ShelfServiceRepository(this._client);

  final ShelfApiClient _client;

  @override
  Future<List<Service>> all() async {
    final decoded = await _client.getAnyJson('/api/v1/services');
    final List<dynamic> list;
    if (decoded is List) {
      list = decoded;
    } else if (decoded is Map<String, dynamic> && decoded['services'] is List) {
      list = decoded['services'] as List<dynamic>;
    } else {
      throw StateError('Unexpected /api/v1/services payload: $decoded');
    }
    return [for (final raw in list) _fromJson(raw as Map<String, dynamic>)];
  }

  @override
  Future<Service> save(Service service) {
    throw UnimplementedError(
      'Service mutations are not yet exposed on the Shelf server.',
    );
  }

  @override
  Future<bool> delete(String serviceId) {
    throw UnimplementedError(
      'Service deletion is not yet exposed on the Shelf server.',
    );
  }

  static Service _fromJson(Map<String, dynamic> j) => Service(
    serviceId: (j['service_id'] ?? j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    serviceType: (j['service_type'] ?? 'Gel').toString(),
    priceRm:
        double.tryParse((j['price_rm'] ?? j['price'] ?? 0).toString()) ?? 0,
    durationMax:
        int.tryParse((j['duration_max'] ?? j['duration'] ?? 120).toString()) ??
        120,
    isActive: j['is_active'] as bool? ?? true,
  );
}
