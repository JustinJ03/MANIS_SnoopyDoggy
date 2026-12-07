import 'package:flutter_application_1/core/utils/formatters.dart';
import 'package:flutter_application_1/features/requests/requests_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  group('UI-03 Appointment requests (FR-10)', () {
    testWidgets('lists the three pending requests', (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      expect(find.text('Tan Mei Ling'), findsOneWidget);
      expect(find.text('Priya Raj'), findsOneWidget);
      expect(find.text('Sarah Lim'), findsOneWidget);
    });

    testWidgets('only Pending requests appear, not Confirmed bookings', (
      tester,
    ) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      expect(
        find.descendant(
          of: find.byType(RequestsScreen),
          matching: find.text('Nurul Izzah'),
        ),
        findsNothing,
      );
    });

    testWidgets('each request shows the service and an unpaid deposit', (
      tester,
    ) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      expect(
        inCard('Tan Mei Ling', find.text('Custom Nail Art')),
        findsOneWidget,
      );
      expect(
        inCard('Priya Raj', find.text('Polygel Extensions')),
        findsOneWidget,
      );
      expect(inCard('Sarah Lim', find.text('Gel Manicure')), findsOneWidget);
      for (final name in ['Tan Mei Ling', 'Priya Raj', 'Sarah Lim']) {
        expect(inCard(name, find.text('Deposit unpaid')), findsOneWidget);
      }
    });

    testWidgets('each request shows its date and time in Malaysia time', (
      tester,
    ) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      expect(
        inCard('Tan Mei Ling', find.text(formatDate(todayMyt()))),
        findsOneWidget,
      );
      expect(
        inCard('Tan Mei Ling', find.text('1:00 PM – 3:30 PM')),
        findsOneWidget,
      );
    });

    testWidgets('every request has Confirm and Reject buttons', (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      expect(find.text('Confirm RM15 deposit'), findsNWidgets(3));
      expect(find.text('Reject'), findsNWidgets(3));
    });

    testWidgets('Confirm asks first and names the customer', (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      await tester.tap(
        inCard('Tan Mei Ling', find.text('Confirm RM15 deposit')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Confirm deposit?'), findsOneWidget);
      expect(
        find.textContaining(
          'Mark the RM15 deposit from Tan Mei Ling as received',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Reject asks first and says the slot will be freed', (
      tester,
    ) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      await tester.tap(inCard('Priya Raj', find.text('Reject')));
      await tester.pumpAndSettle();
      expect(find.text('Reject request?'), findsOneWidget);
      expect(find.textContaining('The slot will be freed.'), findsOneWidget);
    });

    testWidgets('rejecting one request removes only that card', (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'Requests');
      await tester.tap(inCard('Tan Mei Ling', find.text('Reject')));
      await tester.pumpAndSettle();
      await tapAlert(tester, 'Reject');
      expect(find.text('Tan Mei Ling'), findsNothing);
      expect(find.text('Priya Raj'), findsOneWidget);
    });
  });
}
