import 'package:flutter_application_1/features/chatbot/chatbot_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers.dart';

void main() {
  testWidgets('FR-SUS-01: chat log loads one page, then older on request', (
    tester,
  ) async {
    final bot = FakeBotAdmin();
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
      // Built is not on screen (cache extent); bring it fully into view.
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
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
