import 'package:flutter_application_1/services/chatbot_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers.dart';

/// NFR-SUS-01 / NFR-03, WCAG 2.2 AA on every primary screen: 48 × 48 dp
/// touch targets, a label on every tappable control, 4.5:1 text contrast.
Future<void> expectAccessible(WidgetTester tester, String screen) async {
  for (final (name, guideline) in [
    ('48 dp targets', androidTapTargetGuideline),
    ('labelled targets', labeledTapTargetGuideline),
    ('text contrast', textContrastGuideline),
  ]) {
    await expectLater(
      tester,
      meetsGuideline(guideline),
      reason: '$screen: $name',
    );
  }
}

void main() {
  testWidgets('primary screens meet WCAG 2.2 AA guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(
      tester,
      size: const Size(390, 844),
      overrides: [botAdminRepositoryProvider.overrideWithValue(FakeBotAdmin())],
    );
    Future<void> open(String text) async {
      await tester.tap(find.text(text).first);
      await tester.pumpAndSettle();
    }

    await expectAccessible(tester, 'Schedule');
    await tester.tap(cardOf('Aina Sofea'));
    await tester.pumpAndSettle();
    await expectAccessible(tester, 'Appointment detail');
    await tester.pageBack();
    await tester.pumpAndSettle();

    for (final tab in ['Requests', 'Inventory', 'Customers']) {
      await goTab(tester, tab);
      await expectAccessible(tester, tab);
    }
    await open('Aina Sofea');
    await expectAccessible(tester, 'Customer profile');

    await goTab(tester, 'More');
    await expectAccessible(tester, 'More');
    for (final screen in [
      'Services',
      'Sales and reports',
      'Bot Logs & FAQ',
      'Help',
    ]) {
      await open(screen);
      await expectAccessible(tester, screen);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await open('Services');
    await open('Gel Manicure');
    await expectAccessible(tester, 'Service form');
    semantics.dispose();
  });

  testWidgets('auth screens meet WCAG 2.2 AA guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, signedIn: false, size: const Size(390, 844));
    await expectAccessible(tester, 'Welcome');

    await openLogin(tester);
    await expectAccessible(tester, 'Login');

    await tester.pageBack();
    await tester.pumpAndSettle();
    final signUpBtn = find.widgetWithText(OutlinedButton, 'Create account');
    await tester.ensureVisible(signUpBtn);
    await tester.pumpAndSettle();
    await tester.tap(signUpBtn);
    await tester.pumpAndSettle();
    expect(find.text('Create Account'), findsOneWidget);
    await expectAccessible(tester, 'Create account');
    semantics.dispose();
  });
}
