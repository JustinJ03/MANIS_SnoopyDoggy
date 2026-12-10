import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/data_providers.dart' show usingMockDataProvider;

const _chatbotUrl = String.fromEnvironment('CHATBOT_URL');

enum ReplyVerdict { unreviewed, ok, wrong }

enum MessageSender { customer, bot }

class ChatMessageLog {
  const ChatMessageLog({
    required this.messageId,
    required this.customerId,
    required this.sender,
    required this.content,
    required this.createdAt,
    this.feedback = ReplyVerdict.unreviewed,
    this.customerName,
    this.whatsappPhone,
  });

  final String messageId;
  final String customerId;
  final MessageSender sender;
  final String content;
  final DateTime createdAt;
  final ReplyVerdict feedback;
  final String? customerName;
  final String? whatsappPhone;

  ChatMessageLog copyWith({ReplyVerdict? feedback}) => ChatMessageLog(
    messageId: messageId,
    customerId: customerId,
    sender: sender,
    content: content,
    createdAt: createdAt,
    feedback: feedback ?? this.feedback,
    customerName: customerName,
    whatsappPhone: whatsappPhone,
  );

  factory ChatMessageLog.fromJson(Map<String, dynamic> json) {
    final rawFeedback = json['feedback']?.toString().toLowerCase();
    final feedback = switch (rawFeedback) {
      'ok' => ReplyVerdict.ok,
      'wrong' => ReplyVerdict.wrong,
      _ => ReplyVerdict.unreviewed,
    };

    final rawSender = (json['sender'] ?? 'customer').toString().toLowerCase();
    final sender = rawSender == 'bot'
        ? MessageSender.bot
        : MessageSender.customer;

    final customer = json['customers'] is Map<String, dynamic>
        ? json['customers'] as Map<String, dynamic>
        : null;

    return ChatMessageLog(
      messageId: json['message_id'].toString(),
      customerId: json['customer_id'].toString(),
      sender: sender,
      content: (json['content'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      feedback: feedback,
      customerName: customer?['name']?.toString(),
      whatsappPhone: customer?['whatsapp_phone']?.toString(),
    );
  }
}

class FaqEntry {
  const FaqEntry({
    required this.id,
    required this.question,
    required this.answer,
    this.updatedAt,
  });

  final String id;
  final String question;
  final String answer;
  final DateTime? updatedAt;

  FaqEntry copyWith({String? question, String? answer, DateTime? updatedAt}) =>
      FaqEntry(
        id: id,
        question: question ?? this.question,
        answer: answer ?? this.answer,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  factory FaqEntry.fromJson(Map<String, dynamic> json) => FaqEntry(
    id: json['id'].toString(),
    question: (json['question'] ?? '').toString(),
    answer: (json['answer'] ?? '').toString(),
    updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()),
  );
}

/// FR-SUS-01: chat logs grow every day, so they load one page at a time.
const logPageSize = 50;

abstract interface class BotAdminRepository {
  /// The newest [limit] messages, newest first.
  Future<List<ChatMessageLog>> fetchLogs({int limit = logPageSize});
  Future<void> setMessageFeedback(String messageId, ReplyVerdict feedback);
  Future<List<FaqEntry>> fetchFaqs();
  Future<FaqEntry> saveFaq({
    String? id,
    required String question,
    required String answer,
  });
  Future<void> deleteFaq(String id);
}

final botAdminRepositoryProvider = Provider<BotAdminRepository>((ref) {
  if (_chatbotUrl.isNotEmpty) {
    return HttpBotAdminRepository(baseUrl: _chatbotUrl);
  }
  if (ref.watch(usingMockDataProvider)) {
    return MockBotAdminRepository();
  }
  return SupabaseBotAdminRepository(Supabase.instance.client);
});

/// In-memory demo fallback used when running without Supabase or CHATBOT_URL.
class MockBotAdminRepository implements BotAdminRepository {
  final List<ChatMessageLog> _logs = [
    ChatMessageLog(
      messageId: 'mock-msg-2',
      customerId: 'cus-1',
      customerName: 'Aina Sofea',
      whatsappPhone: '+60123456789',
      sender: MessageSender.bot,
      content:
          'A RM15 deposit via Touch ’n Go eWallet confirms your appointment.',
      createdAt: DateTime.now().toUtc().subtract(const Duration(minutes: 10)),
    ),
    ChatMessageLog(
      messageId: 'mock-msg-1',
      customerId: 'cus-1',
      customerName: 'Aina Sofea',
      whatsappPhone: '+60123456789',
      sender: MessageSender.customer,
      content: 'Hi, how do I confirm my booking?',
      createdAt: DateTime.now().toUtc().subtract(const Duration(minutes: 12)),
    ),
  ];

  final List<FaqEntry> _faqs = [
    FaqEntry(
      id: 'mock-faq-1',
      question: 'How do I pay the RM15 booking deposit?',
      answer: 'Transfer RM15 via Touch ’n Go eWallet so the salon can confirm your slot.',
      updatedAt: DateTime.now().toUtc(),
    ),
  ];

  var _nextId = 2;

  @override
  Future<List<ChatMessageLog>> fetchLogs({int limit = logPageSize}) async =>
      _logs.take(limit).toList();

  @override
  Future<void> setMessageFeedback(
    String messageId,
    ReplyVerdict feedback,
  ) async {
    for (var i = 0; i < _logs.length; i++) {
      if (_logs[i].messageId == messageId) {
        _logs[i] = _logs[i].copyWith(feedback: feedback);
      }
    }
  }

  @override
  Future<List<FaqEntry>> fetchFaqs() async => List.unmodifiable(_faqs);

  @override
  Future<FaqEntry> saveFaq({
    String? id,
    required String question,
    required String answer,
  }) async {
    final now = DateTime.now().toUtc();
    if (id == null) {
      final created = FaqEntry(
        id: 'mock-faq-${_nextId++}',
        question: question,
        answer: answer,
        updatedAt: now,
      );
      _faqs.insert(0, created);
      return created;
    }
    final updated = FaqEntry(
      id: id,
      question: question,
      answer: answer,
      updatedAt: now,
    );
    final idx = _faqs.indexWhere((f) => f.id == id);
    if (idx >= 0) {
      _faqs[idx] = updated;
    } else {
      _faqs.insert(0, updated);
    }
    return updated;
  }

  @override
  Future<void> deleteFaq(String id) async {
    _faqs.removeWhere((f) => f.id == id);
  }
}

/// Reads and updates `public.chat_messages` and `public.faq_entries` in Supabase.
class SupabaseBotAdminRepository implements BotAdminRepository {
  SupabaseBotAdminRepository(this._client);

  final SupabaseClient _client;

  static const _messagesTable = 'chat_messages';
  static const _faqsTable = 'faq_entries';

  @override
  Future<List<ChatMessageLog>> fetchLogs({int limit = logPageSize}) async {
    final rows = await _client
        .from(_messagesTable)
        .select(
          'message_id, customer_id, sender, content, feedback, created_at, '
          'customers(name, whatsapp_phone)',
        )
        .order('created_at', ascending: false)
        .limit(limit);
    return [for (final row in rows) ChatMessageLog.fromJson(row)];
  }

  @override
  Future<void> setMessageFeedback(
    String messageId,
    ReplyVerdict feedback,
  ) async {
    // DB check constraint allows only NULL, 'ok', or 'wrong'.
    final dbValue = switch (feedback) {
      ReplyVerdict.ok => 'ok',
      ReplyVerdict.wrong => 'wrong',
      ReplyVerdict.unreviewed => null,
    };
    await _client
        .from(_messagesTable)
        .update({'feedback': dbValue})
        .eq('message_id', messageId);
  }

  @override
  Future<List<FaqEntry>> fetchFaqs() async {
    final rows = await _client
        .from(_faqsTable)
        .select('id, question, answer, updated_at')
        .order('updated_at', ascending: false);
    return [for (final row in rows) FaqEntry.fromJson(row)];
  }

  @override
  Future<FaqEntry> saveFaq({
    String? id,
    required String question,
    required String answer,
  }) async {
    final payload = {
      'question': question,
      'answer': answer,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    final row = id == null
        ? await _client
              .from(_faqsTable)
              .insert(payload)
              .select('id, question, answer, updated_at')
              .single()
        : await _client
              .from(_faqsTable)
              .update(payload)
              .eq('id', id)
              .select('id, question, answer, updated_at')
              .single();
    return FaqEntry.fromJson(row);
  }

  @override
  Future<void> deleteFaq(String id) async {
    await _client.from(_faqsTable).delete().eq('id', id);
  }
}

class HttpBotAdminRepository implements BotAdminRepository {
  HttpBotAdminRepository({required this.baseUrl});
  final String baseUrl;

  static const _headers = {
    'Content-Type': 'application/json',
    'ngrok-skip-browser-warning': 'true',
  };

  void _ensureConfigured() {
    if (baseUrl.isEmpty) {
      throw StateError('CHATBOT_URL is not configured in env.json.');
    }
  }

  @override
  Future<List<ChatMessageLog>> fetchLogs({int limit = logPageSize}) async {
    _ensureConfigured();
    final res = await http.get(
      Uri.parse('$baseUrl/api/v1/bot/logs?limit=$limit'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to load logs (${res.statusCode})');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return [
      for (final item in list)
        ChatMessageLog.fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> setMessageFeedback(
    String messageId,
    ReplyVerdict feedback,
  ) async {
    _ensureConfigured();
    final dbValue = switch (feedback) {
      ReplyVerdict.ok => 'ok',
      ReplyVerdict.wrong => 'wrong',
      ReplyVerdict.unreviewed => null,
    };
    final res = await http.patch(
      Uri.parse('$baseUrl/api/v1/bot/logs/$messageId'),
      headers: _headers,
      body: jsonEncode({'feedback': dbValue}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to update feedback (${res.statusCode})');
    }
  }

  @override
  Future<List<FaqEntry>> fetchFaqs() async {
    _ensureConfigured();
    final res = await http.get(
      Uri.parse('$baseUrl/api/v1/bot/faqs'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to load FAQs (${res.statusCode})');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return [
      for (final item in list) FaqEntry.fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<FaqEntry> saveFaq({
    String? id,
    required String question,
    required String answer,
  }) async {
    _ensureConfigured();
    final isNew = id == null;
    final uri = isNew
        ? Uri.parse('$baseUrl/api/v1/bot/faqs')
        : Uri.parse('$baseUrl/api/v1/bot/faqs/$id');
    final body = jsonEncode({'question': question, 'answer': answer});

    final res = isNew
        ? await http.post(uri, headers: _headers, body: body)
        : await http.put(uri, headers: _headers, body: body);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to save FAQ (${res.statusCode})');
    }
    return FaqEntry.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  @override
  Future<void> deleteFaq(String id) async {
    _ensureConfigured();
    final res = await http.delete(
      Uri.parse('$baseUrl/api/v1/bot/faqs/$id'),
      headers: _headers,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to delete FAQ (${res.statusCode})');
    }
  }
}

final bookingApiClientProvider = Provider<BookingApiClient>((ref) {
  return BookingApiClient(baseUrl: _chatbotUrl);
});

/// Client for connecting any Flutter mobile/web app to the Universal Booking Engine.
class BookingApiClient {
  final String baseUrl;

  BookingApiClient({required this.baseUrl});

  /// 1. Fetch available appointment services
  Future<List<Map<String, dynamic>>> getServices() async {
    final response = await http.get(
      Uri.parse('$baseUrl/api/v1/bookings/services'),
    );
    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(jsonDecode(response.body));
    }
    throw Exception('Failed to fetch services: ${response.body}');
  }

  /// 2. Check open slots for a specific date (YYYY-MM-DD)
  Future<Map<String, dynamic>> getAvailability({
    required String dateStr,
    int serviceId = 1,
  }) async {
    final url =
        '$baseUrl/api/v1/bookings/availability?target_date=$dateStr&service_id=$serviceId';
    final response = await http.get(Uri.parse(url));
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Failed to fetch availability: ${response.body}');
  }

  /// 3. Create a reservation directly from Flutter UI
  Future<Map<String, dynamic>> createBooking({
    required int serviceId,
    required String customerName,
    required String customerPhone,
    required String bookingDate, // 'YYYY-MM-DD'
    required String startTime, // '14:00:00'
    String? customerEmail,
    String? notes,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/v1/bookings'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'service_id': serviceId,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        'customer_email': customerEmail,
        'booking_date': bookingDate,
        'start_time': startTime,
        'channel': 'FLUTTER_APP',
        'notes': notes,
      }),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body);
    }
    throw Exception('Booking failed: ${response.body}');
  }

  /// 4. Send message to In-App AI Chatbot screen
  Future<String> sendMessageToAI({
    required String sessionId,
    required String message,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/v1/chat'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'session_id': sessionId,
        'message': message,
        'channel': 'FLUTTER_APP',
      }),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['reply'] as String;
    }
    throw Exception('AI Chat error: ${response.body}');
  }
}
