import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

Future<void> openDetail(WidgetTester tester, String customer) async {
  await pumpApp(tester);
  await tester.tap(cardOf(customer));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('UI-04 shows full booking info', (tester) async {
    await openDetail(tester, 'Aina Sofea');
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Deposit received'), findsOneWidget);
    expect(find.text('+60123456701'), findsOneWidget);
    expect(find.text('Allergy: Acetone'), findsOneWidget);
    expect(find.text('Remarks: Use acetone-free remover.'), findsOneWidget);
    expect(find.text('Gel Manicure'), findsOneWidget);
  });

  testWidgets(
    'BR-12: Mark completed records the sale, deducts stock, adds history',
    (tester) async {
      await openDetail(tester, 'Nurul Izzah');
      await tester.tap(find.text('Mark completed'));
      await tester.pumpAndSettle();
      await tapAlert(tester, 'Mark completed');

      expect(find.text('Completed. RM 120.00 recorded.'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Mark completed'), findsNothing);
      expect(find.text('Cancel booking'), findsNothing);

      // FR-11: the visit now shows in the customer's history.
      await tester.tap(find.text('Nurul Izzah'));
      await tester.pumpAndSettle();
      expect(find.text('Acrylic Extensions'), findsOneWidget);

      // FR-07: one pack of tips used.
      await goTab(tester, 'Inventory');
      expect(find.text('5 packs · reorder at 2'), findsOneWidget);
    },
  );

  testWidgets('pending booking can be cancelled but not completed', (
    tester,
  ) async {
    await openDetail(tester, 'Tan Mei Ling');
    expect(find.text('Mark completed'), findsNothing);
    await tester.tap(find.text('Cancel booking'));
    await tester.pumpAndSettle();
    await tapAlert(tester, 'Cancel booking');
    expect(find.text('Booking cancelled.'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
  });
}
