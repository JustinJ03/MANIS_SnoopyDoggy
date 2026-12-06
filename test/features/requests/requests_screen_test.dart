import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

Future<void> decide(WidgetTester tester, String customer, String button) async {
  await tester.tap(inCard(customer, find.text(button)));
  await tester.pumpAndSettle();
  await tapAlert(tester, switch (button) {
    'Reject' => 'Reject',
    'Approve cancellation' => 'Approve',
    'Keep booking' => 'Keep',
    _ => 'Confirm',
  });
}

void main() {
  testWidgets('confirm deposit removes the card; Schedule shows Confirmed', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Requests');
    expect(inCard('Tan Mei Ling', find.text('Deposit unpaid')), findsOneWidget);

    await decide(tester, 'Tan Mei Ling', 'Confirm RM15 deposit');
    expect(find.text('Tan Mei Ling'), findsNothing);
    expect(
      find.text('Confirmed Tan Mei Ling. Deposit received.'),
      findsOneWidget,
    );

    await goTab(tester, 'Schedule');
    expect(inCard('Tan Mei Ling', find.text('Confirmed')), findsOneWidget);
    expect(find.text('2 of 5 slots free'), findsOneWidget); // still blocked
  });

  testWidgets('reject cancels the request and frees the slot', (tester) async {
    await pumpApp(tester);
    await goTab(tester, 'Requests');
    await decide(tester, 'Tan Mei Ling', 'Reject');
    expect(find.text('Tan Mei Ling'), findsNothing);

    await goTab(tester, 'Schedule');
    expect(inCard('Tan Mei Ling', find.text('Cancelled')), findsOneWidget);
    expect(find.text('3 of 5 slots free'), findsOneWidget);
  });

  testWidgets('cancelling the dialog changes nothing', (tester) async {
    await pumpApp(tester);
    await goTab(tester, 'Requests');
    await tester.tap(inCard('Priya Raj', find.text('Reject')));
    await tester.pumpAndSettle();
    await tapAlert(tester, 'Cancel');
    expect(find.text('Priya Raj'), findsOneWidget);
  });

  testWidgets('customer cancellation requests are listed for the owner', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Requests');
    expect(find.text('Cancellation requests'), findsOneWidget);
    expect(find.text('Booking requests'), findsOneWidget);
    expect(
      inCard('Aina Sofea', find.text('Cancellation Requested')),
      findsOneWidget,
    );
    expect(inCard('Aina Sofea', find.text('Keep booking')), findsOneWidget);
  });

  testWidgets('approving a cancellation removes it from Requests', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Requests');
    await decide(tester, 'Aina Sofea', 'Approve cancellation');
    expect(find.text('Aina Sofea'), findsNothing);
    expect(find.text('Cancellation requests'), findsNothing);
    expect(
      find.text("Cancelled Aina Sofea's booking. Slot freed."),
      findsOneWidget,
    );
  });

  testWidgets('keeping a booking declines the cancellation', (tester) async {
    await pumpApp(tester);
    await goTab(tester, 'Requests');
    await decide(tester, 'Aina Sofea', 'Keep booking');
    expect(find.text('Aina Sofea'), findsNothing);
    expect(
      find.text("Kept Aina Sofea's booking. Still confirmed."),
      findsOneWidget,
    );
  });

  testWidgets('no pending requests shows the empty text', (tester) async {
    await pumpApp(tester);
    await goTab(tester, 'Requests');
    for (final name in ['Tan Mei Ling', 'Priya Raj', 'Sarah Lim']) {
      await decide(tester, name, 'Reject');
    }
    await decide(tester, 'Aina Sofea', 'Keep booking');
    expect(find.text('No new requests'), findsOneWidget);
  });
}
