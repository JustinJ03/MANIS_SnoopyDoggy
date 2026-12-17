// Chatbot data shown on UI-09: WhatsApp message logs and FAQ entries.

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
    // Supabase calls the key `faq_id`; the HTTP API still sends `id`.
    id: (json['faq_id'] ?? json['id']).toString(),
    question: (json['question'] ?? '').toString(),
    answer: (json['answer'] ?? '').toString(),
    updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()),
  );
}
