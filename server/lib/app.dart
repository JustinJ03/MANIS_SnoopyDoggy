import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

/// Builds the root Shelf [Handler] with logging, CORS, and API routes.
Handler createAppHandler() {
  final router = Router()
    ..get('/', _rootHandler)
    ..get('/health', _healthHandler)
    ..get('/api/v1/echo/<message>', _echoParamHandler)
    ..post('/api/v1/echo', _echoBodyHandler);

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
  return _jsonResponse(200, {
    'message': Uri.decodeComponent(message),
  });
}

Future<Response> _echoBodyHandler(Request request) async {
  final body = await request.readAsString();
  if (body.trim().isEmpty) {
    return _jsonResponse(400, {'error': 'Request body must not be empty'});
  }

  try {
    final decoded = jsonDecode(body);
    return _jsonResponse(200, {'received': decoded});
  } on FormatException {
    return _jsonResponse(400, {'error': 'Invalid JSON payload'});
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
    'access-control-allow-headers':
        'Origin, Content-Type, Accept, Authorization, ngrok-skip-browser-warning',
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
