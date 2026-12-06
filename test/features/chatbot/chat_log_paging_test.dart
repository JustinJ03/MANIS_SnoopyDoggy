import 'package:flutter_application_1/features/chatbot/chatbot_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers.dart';

/// 120 stored messages; returns only the newest [limit] like the API.
class _PagedBot implements BotAdminRepository {
  final limits = <int>[];

  @override
  Future<List<ChatMessageLog>> fetchLogs({int limit = logPageSize}) async {
    limits.add(limit);
    return [
      for (var i = 0; i < limit && i < 120; i++)
        ChatMessageLog(
          messageId: 'm$i',
          customerId: 'cus-1',
          sender: MessageSender.customer,
          content: 'Message $i',
          createdAt: DateTime.utc(2026, 12, 6).subtract(Duration(minutes: i)),
        ),
    ];
  }

  @override
  Future<List<FaqEntry>> fetchFaqs() async => const [];

  @override
  Future<void> setMessageFeedback(String id, ReplyVerdict f) async {}

  @override
  Future<FaqEntry> saveFaq({
    String? id,
    required String question,
    required String answer,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteFaq(String id) async {}
}

void main() {
  testWidgets('FR-SUS-01: chat log loads one page, then older on request', (
    tester,
  ) async {
    final bot = _PagedBot();
    await pumpApp(
      tester,
      overrides: [botAdminRepositoryProvider.overrideWithValue(bot)],
    );
    await goTab(tester, 'More');
    await tester.tap(find.text('Bot Logs & FAQ'));
    await tester.pumpAndSettle();
    expect(bot.limits, [logPageSize]);

    final more = find.text('Load older messages');
    final logList = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    for (final expected in [100, 150]) {
      await tester.scrollUntilVisible(more, 600, scrollable: logList);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(bot.limits.last, expected);
    }
    // 150 asked, 120 exist: everything is loaded, so no button.
    await tester.scrollUntilVisible(
      find.text('Message 119'),
      600,
      scrollable: logList,
    );
    expect(more, findsNothing);
  });
}
