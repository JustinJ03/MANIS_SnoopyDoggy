import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers.dart';

Future<void> openDetail(WidgetTester tester, String customer) async {
  await pumpApp(tester);
  final card = cardOf(customer);
  await tester.ensureVisible(card);
  await tester.tap(card);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'UI-04 shows Figma appointment detail, deposit, and allergy card',
    (tester) async {
      await openDetail(tester, 'Aina Sofea');
      expect(find.text('Appointment detail'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Deposit received'), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text('+60123456701'), findsOneWidget);
      expect(find.text('Allergy notes'), findsOneWidget);
      expect(find.text('Allergy: Acetone'), findsOneWidget);
      expect(find.textContaining('Use acetone-free remover.'), findsOneWidget);
      expect(find.text('Gel Manicure'), findsWidgets);
      expect(find.text('Complete appointment'), findsOneWidget);
    },
  );

  testWidgets('requires selecting a payment method before recording sale', (
    tester,
  ) async {
    await openDetail(tester, 'Nurul Izzah');
    final submit = find.text('Mark completed & record sale');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(
      find.text('Select a payment method to record the sale.'),
      findsOneWidget,
    );
    expect(find.text('Sale Recorded'), findsNothing);
  });

  testWidgets(
    'BR-12: selecting Cash and completing records sale, shows Sale Recorded '
    'receipt, deducts stock, and adds history',
    (tester) async {
      await openDetail(tester, 'Nurul Izzah');

      // Open inline payment dropdown and pick Cash.
      await tester.tap(find.text('Select Payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cash'));
      await tester.pumpAndSettle();

      final submit = find.text('Mark completed & record sale');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      // Shows Sale Recorded receipt view (UI-04 record sale cash).
      expect(find.text('Sale Recorded'), findsOneWidget);
      expect(find.text('Cash Payment Recorded'), findsOneWidget);
      expect(find.text('SALE & BOOKING LEDGER'), findsOneWidget);
      expect(find.text('Net Sale Recorded'), findsOneWidget);
      expect(find.text('RM 120.00'), findsWidgets);

      // Return to schedule.
      final backBtn = find.text('Back to Schedule');
      await tester.ensureVisible(backBtn);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      // FR-11: the visit shows in the customer's history.
      await goTab(tester, 'Customers');
      await tester.tap(find.text('Nurul Izzah'));
      await tester.pumpAndSettle();
      expect(find.text('Acrylic Extensions'), findsWidgets);
      expect(find.text('Completed'), findsWidgets);

      // FR-07: one pack of tips used.
      await goTab(tester, 'Inventory');
      expect(find.text('5 packs · reorder at 2'), findsOneWidget);

      // FR-12: the sale is in this month's report (seeded RM 570 + RM 120).
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go('/more/reports');
      await tester.pumpAndSettle();
      expect(find.text('RM 690.00'), findsOneWidget);
    },
  );

  testWidgets('Touch n Go completion shows TNG QR merchant summary', (
    tester,
  ) async {
    await openDetail(tester, 'Aina Sofea');

    await tester.tap(find.text('Select Payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Touch ’n Go eWallet'));
    await tester.pumpAndSettle();

    final submit = find.text('Mark completed & record sale');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Sale Recorded'), findsOneWidget);
    expect(find.textContaining('Scan Touch'), findsOneWidget);
    expect(find.text('Salon Merchant Account'), findsOneWidget);
    expect(find.text('Total Due'), findsOneWidget);
  });

  testWidgets('pending booking can be cancelled but not completed', (
    tester,
  ) async {
    await openDetail(tester, 'Tan Mei Ling');
    expect(find.text('Complete appointment'), findsNothing);
    expect(find.text('Mark completed & record sale'), findsNothing);

    final cancelBtn = find.text('Cancel appointment');
    await tester.ensureVisible(cancelBtn);
    await tester.tap(cancelBtn);
    await tester.pumpAndSettle();
    await tapAlert(tester, 'Cancel appointment');
    expect(find.text('Booking cancelled.'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
  });
}
