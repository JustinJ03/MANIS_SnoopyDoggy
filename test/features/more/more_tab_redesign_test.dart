import 'package:flutter_application_1/services/chatbot_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers.dart';

void main() {
  testWidgets('More screen renders Figma SALON TOOLS header and 5 tool cards', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'More');

    expect(find.text('SALON TOOLS'), findsOneWidget);
    expect(find.text('Manage by.cashlyn'), findsOneWidget);
    expect(find.text('Services'), findsOneWidget);
    expect(find.text('Sales and reports'), findsOneWidget);
    expect(find.text('Bot Logs & FAQ'), findsOneWidget);
    expect(find.text('Help'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets(
    'Services screen renders SALON CATALOG, Active/Inactive filters, and Deactivate/Activate dialogs',
    (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'More');
      await tester.tap(find.text('Services'));
      await tester.pumpAndSettle();

      expect(find.text('SALON CATALOG'), findsOneWidget);
      expect(find.text('Active (5)'), findsOneWidget);
      expect(find.text('Inactive (1)'), findsOneWidget);

      // Filter to Inactive only -> shows French Tips, hides Gel Manicure.
      await tester.tap(find.text('Inactive (1)'));
      await tester.pumpAndSettle();
      expect(find.text('French Tips'), findsOneWidget);
      expect(find.text('Gel Manicure'), findsNothing);

      // Activate French Tips via confirmation dialog.
      await tester.tap(inCard('French Tips', find.text('Activate')));
      await tester.pumpAndSettle();
      expect(find.text('Activate this service?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Activate'));
      await tester.pumpAndSettle();

      expect(find.text('Active (6)'), findsOneWidget);
      expect(find.text('Inactive (0)'), findsOneWidget);

      // Switch to Active filter and deactivate Gel Manicure.
      await tester.tap(find.text('Active (6)'));
      await tester.pumpAndSettle();
      final deactivateBtn = inCard('Gel Manicure', find.text('Deactivate'));
      await tester.ensureVisible(deactivateBtn);
      await tester.pumpAndSettle();
      await tester.tap(deactivateBtn);
      await tester.pumpAndSettle();
      expect(find.text('Deactivate this service?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Deactivate'));
      await tester.pumpAndSettle();

      expect(find.text('Active (5)'), findsOneWidget);
      expect(find.text('Inactive (1)'), findsOneWidget);
    },
  );

  testWidgets('Sales and reports renders Figma MONTHLY SALES LEDGER layout', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'More');
    await tester.tap(find.text('Sales and reports'));
    await tester.pumpAndSettle();

    expect(find.text('MONTHLY SALES LEDGER'), findsOneWidget);
    expect(find.text('TOTAL REVENUE'), findsOneWidget);
    expect(find.text('Appointments'), findsOneWidget);
    expect(find.text('By services'), findsOneWidget);
  });

  testWidgets(
    'Chatbot and FAQ supports Chat Logs search, FAQ Entries search, full-page Add/Edit FAQ, and Delete FAQ dialog',
    (tester) async {
      final bot = FakeBotAdmin();
      await pumpApp(
        tester,
        overrides: [botAdminRepositoryProvider.overrideWithValue(bot)],
      );
      await goTab(tester, 'More');
      await tester.tap(find.text('Bot Logs & FAQ'));
      await tester.pumpAndSettle();

      expect(find.text('Chatbot and FAQ'), findsOneWidget);
      expect(find.text('Chat Logs'), findsOneWidget);
      expect(find.text('FAQ Entries'), findsOneWidget);

      // Search Chat Logs.
      await tester.enterText(
        find.widgetWithText(TextField, 'Search customer conversations…'),
        'Message 7',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(Card),
          matching: find.text('Message 7'),
        ),
        findsOneWidget,
      );
      expect(find.text('Message 0'), findsNothing);

      // Switch to FAQ Entries tab.
      await tester.tap(find.text('FAQ Entries'));
      await tester.pumpAndSettle();

      // Open full-page Add FAQ screen.
      await tester.tap(find.text('+ Add FAQ'));
      await tester.pumpAndSettle();
      expect(find.text('CUSTOMER ASSISTANT / FAQ'), findsOneWidget);
      expect(find.text('New FAQ entry'), findsOneWidget);
      expect(find.text('Used in WhatsApp'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('faq_question_field')),
        'How much is the deposit?',
      );
      await tester.enterText(
        find.byKey(const ValueKey('faq_answer_field')),
        'RM15 paid via Touch n Go.',
      );
      final saveFaqBtn = find.text('Save FAQ');
      await tester.ensureVisible(saveFaqBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveFaqBtn);
      await tester.pumpAndSettle();

      expect(find.text('How much is the deposit?'), findsOneWidget);
      expect(find.text('FAQ saved.'), findsOneWidget);

      // Edit the FAQ entry on full-page Edit answer screen.
      final editBtn = inCard('How much is the deposit?', find.text('Edit'));
      await tester.ensureVisible(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(editBtn);
      await tester.pumpAndSettle();
      expect(find.text('Edit answer'), findsOneWidget);
      expect(find.text('Update an answer'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('faq_answer_field')),
        'RM15 via Touch n Go eWallet before confirmation.',
      );
      final saveChangesBtn = find.text('Save changes');
      await tester.ensureVisible(saveChangesBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveChangesBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('RM15 via Touch n Go eWallet before confirmation.'),
        findsOneWidget,
      );

      // Search FAQ Entries.
      final faqSearch = find.widgetWithText(TextField, 'Search FAQ questions…');
      await tester.enterText(faqSearch, 'nonexistent query');
      await tester.pumpAndSettle();
      expect(find.text('How much is the deposit?'), findsNothing);
      await tester.enterText(faqSearch, 'deposit');
      await tester.pumpAndSettle();
      expect(find.text('How much is the deposit?'), findsOneWidget);

      // Delete the newly added FAQ via Figma confirmation dialog.
      final deleteBtn = inCard('How much is the deposit?', find.text('Delete'));
      await tester.ensureVisible(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('FAQ MANAGEMENT'), findsOneWidget);
      expect(find.text('Delete this FAQ?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete FAQ'));
      await tester.pumpAndSettle();

      expect(find.text('How much is the deposit?'), findsNothing);
    },
  );

  testWidgets(
    'Help screen renders OWNER GUIDE cards and opens step-by-step subpages',
    (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'More');
      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();

      expect(find.text('OWNER GUIDE'), findsOneWidget);
      expect(find.text('How can I help?'), findsOneWidget);
      expect(find.text('Review booking requests'), findsOneWidget);
      expect(find.text('Complete a visit'), findsOneWidget);
      expect(find.text('Update stock'), findsOneWidget);
      expect(find.text('Export monthly sales'), findsOneWidget);
      expect(find.text('When the assistant is offline'), findsOneWidget);

      await tester.tap(find.text('Review booking requests'));
      await tester.pumpAndSettle();

      expect(find.text('Check the request'), findsOneWidget);
      expect(find.text('Cancellations and reschedules'), findsOneWidget);
      expect(find.text('Where confirmed bookings go'), findsOneWidget);
    },
  );

  testWidgets(
    'Bot Logs & FAQ works in default mock mode without Supabase initialized',
    (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'More');
      await tester.tap(find.text('Bot Logs & FAQ'));
      await tester.pumpAndSettle();

      expect(find.text('Chatbot and FAQ'), findsOneWidget);
      expect(find.text('Chat Logs'), findsOneWidget);
      expect(find.text('FAQ Entries'), findsOneWidget);
    },
  );
}
