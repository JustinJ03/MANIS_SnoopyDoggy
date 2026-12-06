import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

void main() {
  testWidgets('NFR-01: search filters by name and phone as you type', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Customers');
    expect(find.text('Aina Sofea'), findsOneWidget);
    expect(find.text('Sarah Lim'), findsOneWidget);

    await tester.enterText(find.byType(CupertinoSearchTextField), 'sarah');
    await tester.pump();
    expect(find.text('Sarah Lim'), findsOneWidget);
    expect(find.text('Aina Sofea'), findsNothing);

    await tester.enterText(
      find.byType(CupertinoSearchTextField),
      '0123-456701',
    );
    await tester.pump();
    expect(find.text('Aina Sofea'), findsOneWidget);
    expect(find.text('Sarah Lim'), findsNothing);

    await tester.enterText(find.byType(CupertinoSearchTextField), 'zzz');
    await tester.pump();
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('FR-11: profile shows allergy, remarks, designs and visits', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Customers');
    await tester.tap(find.text('Aina Sofea'));
    await tester.pumpAndSettle();

    expect(find.text('Allergy: Acetone'), findsOneWidget);
    expect(find.text('Shape: Almond'), findsOneWidget);
    expect(find.text('Use acetone-free remover.'), findsOneWidget);
    expect(find.text('Sakura blossom'), findsOneWidget);
    // apt-8 is completed; today's confirmed apt-1 is not a past visit yet.
    expect(find.text('Custom Nail Art'), findsOneWidget);
    expect(find.text('Gel Manicure'), findsNothing);
  });

  testWidgets('UI-10: help topics expand to show steps', (tester) async {
    await pumpApp(tester);
    await goTab(tester, 'More');
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finishing an appointment'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mark completed'), findsOneWidget);
  });
}
