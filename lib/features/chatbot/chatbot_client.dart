import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

const _chatbotUrl = String.fromEnvironment('CHATBOT_URL');

enum ReplyVerdict { unreviewed, ok, wrong }

class BotConversationLog {
  const BotConversationLog({
    required this.id,
    required this.sessionId,
    required this.channel,
    required this.customerMessage,
    required this.botReply,
    required this.timestamp,
    this.verdict = ReplyVerdict.unreviewed,
  });

  final String id;
  final String sessionId;
  final String channel;
  final String customerMessage;
  final String botReply;
  final DateTime timestamp;
  final ReplyVerdict verdict;

  BotConversationLog copyWith({ReplyVerdict? verdict}) => BotConversationLog(
    id: id,
    sessionId: sessionId,
    channel: channel,
    customerMessage: customerMessage,
    botReply: botReply,
    timestamp: timestamp,
    verdict: verdict ?? this.verdict,
  );

  factory BotConversationLog.fromJson(Map<String, dynamic> json) {
    final rawVerdict = (json['verdict'] ?? json['rating'] ?? 'unreviewed')
        .toString()
        .toLowerCase();
    final verdict = switch (rawVerdict) {
      'ok' => ReplyVerdict.ok,
      'wrong' => ReplyVerdict.wrong,
      _ => ReplyVerdict.unreviewed,
    };
    return BotConversationLog(
      id: json['id'].toString(),
      sessionId: (json['session_id'] ?? '').toString(),
      channel: (json['channel'] ?? 'WHATSAPP').toString(),
      customerMessage: (json['customer_message'] ?? '').toString(),
      botReply: (json['bot_reply'] ?? '').toString(),
      timestamp:
          DateTime.tryParse((json['timestamp'] ?? '').toString()) ??
          DateTime.now(),
      verdict: verdict,
    );
  }
}

class FaqEntry {
  const FaqEntry({
    required this.id,
    required this.question,
    required this.answer,
  });

  final String id;
  final String question;
  final String answer;

  FaqEntry copyWith({String? question, String? answer}) => FaqEntry(
    id: id,
    question: question ?? this.question,
    answer: answer ?? this.answer,
  );

  factory FaqEntry.fromJson(Map<String, dynamic> json) => FaqEntry(
    id: json['id'].toString(),
    question: (json['question'] ?? '').toString(),
    answer: (json['answer'] ?? '').toString(),
  );
}

abstract interface class BotAdminRepository {
  Future<List<BotConversationLog>> fetchLogs();
  Future<void> setLogVerdict(String logId, ReplyVerdict verdict);
  Future<List<FaqEntry>> fetchFaqs();
  Future<FaqEntry> saveFaq({
    String? id,
    required String question,
    required String answer,
  });
  Future<void> deleteFaq(String id);
}

final botAdminRepositoryProvider = Provider<BotAdminRepository>((ref) {
  if (_chatbotUrl.isEmpty) return MockBotAdminRepository();
  return HttpBotAdminRepository(baseUrl: _chatbotUrl);
});

class HttpBotAdminRepository implements BotAdminRepository {
  HttpBotAdminRepository({required this.baseUrl});
  final String baseUrl;

  @override
  Future<List<BotConversationLog>> fetchLogs() async {
    final res = await http.get(Uri.parse('$baseUrl/api/v1/bot/logs'));
    if (res.statusCode != 200) {
      throw Exception('Failed to load logs (${res.statusCode})');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return [
      for (final item in list)
        BotConversationLog.fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> setLogVerdict(String logId, ReplyVerdict verdict) async {
    final res = await http.patch(
      Uri.parse('$baseUrl/api/v1/bot/logs/$logId'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'verdict': verdict.name}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to update verdict (${res.statusCode})');
    }
  }

  @override
  Future<List<FaqEntry>> fetchFaqs() async {
    final res = await http.get(Uri.parse('$baseUrl/api/v1/bot/faqs'));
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
    final isNew = id == null;
    final uri = isNew
        ? Uri.parse('$baseUrl/api/v1/bot/faqs')
        : Uri.parse('$baseUrl/api/v1/bot/faqs/$id');
    final body = jsonEncode({'question': question, 'answer': answer});
    const headers = {'Content-Type': 'application/json'};

    final res = isNew
        ? await http.post(uri, headers: headers, body: body)
        : await http.put(uri, headers: headers, body: body);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to save FAQ (${res.statusCode})');
    }
    return FaqEntry.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  @override
  Future<void> deleteFaq(String id) async {
    final res = await http.delete(Uri.parse('$baseUrl/api/v1/bot/faqs/$id'));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to delete FAQ (${res.statusCode})');
    }
  }
}

class MockBotAdminRepository implements BotAdminRepository {
  final List<BotConversationLog> _logs = [
    BotConversationLog(
      id: 'log-1',
      sessionId: 'wa-60123456789',
      channel: 'WHATSAPP',
      customerMessage: 'Hi, do you have slots for a full groom this Saturday?',
      botReply: 'Yes! We have openings at 10:00 AM and 2:30 PM this Saturday. Which slot works for you?',
      timestamp: DateTime.now().subtract(const Duration(minutes: 42)),
      verdict: ReplyVerdict.ok,
    ),
    BotConversationLog(
      id: 'log-2',
      sessionId: 'wa-60198765432',
      channel: 'WHATSAPP',
      customerMessage: 'How much is nail clipping only?',
      botReply: 'Nail clipping starts at RM 35 as an add-on service.',
      timestamp: DateTime.now().subtract(const Duration(hours: 3)),
      verdict: ReplyVerdict.wrong,
    ),
    BotConversationLog(
      id: 'log-3',
      sessionId: 'flutter-173324',
      channel: 'FLUTTER_APP',
      customerMessage: 'Where is your salon located?',
      botReply: 'We are open Tuesday to Sunday, 9:30 AM – 6:30 PM. Share your preferred day to book!',
      timestamp: DateTime.now().subtract(const Duration(hours: 5)),
    ),
  ];

  final List<FaqEntry> _faqs = [
    const FaqEntry(
      id: 'faq-1',
      question: 'What are your opening hours?',
      answer: 'Tuesday to Sunday, 9:30 AM – 6:30 PM. Closed on Mondays.',
    ),
    const FaqEntry(
      id: 'faq-2',
      question: 'How much is nail clipping?',
      answer:
          'Nail clipping is RM 15 standalone or RM 10 as a grooming add-on.',
    ),
    const FaqEntry(
      id: 'faq-3',
      question: 'Do you accept walk-ins?',
      answer: 'We recommend booking in advance, though same-day slots are welcome if available.',
    ),
  ];

  @override
  Future<List<BotConversationLog>> fetchLogs() async => List.of(_logs);

  @override
  Future<void> setLogVerdict(String logId, ReplyVerdict verdict) async {
    final idx = _logs.indexWhere((l) => l.id == logId);
    if (idx != -1) {
      _logs[idx] = _logs[idx].copyWith(verdict: verdict);
    }
  }

  @override
  Future<List<FaqEntry>> fetchFaqs() async => List.of(_faqs);

  @override
  Future<FaqEntry> saveFaq({
    String? id,
    required String question,
    required String answer,
  }) async {
    if (id == null) {
      final created = FaqEntry(
        id: 'faq-${DateTime.now().millisecondsSinceEpoch}',
        question: question,
        answer: answer,
      );
      _faqs.insert(0, created);
      return created;
    }
    final idx = _faqs.indexWhere((f) => f.id == id);
    final updated = FaqEntry(id: id, question: question, answer: answer);
    if (idx != -1) _faqs[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteFaq(String id) async {
    _faqs.removeWhere((f) => f.id == id);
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
