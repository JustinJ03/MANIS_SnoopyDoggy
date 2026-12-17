import 'package:flutter_application_1/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Next day'));
  await tester.pumpAndSettle();
}

Future<void> _previous(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Previous day'));
  await tester.pumpAndSettle();
}

void main() {
  group('UI-02 Daily schedule (FR-09, FR-11)', () {
    testWidgets('opens on today in Malaysia Time', (tester) async {
      await pumpApp(tester);
      expect(find.text('Today · ${formatDate(todayMyt())}'), findsOneWidget);
    });

    testWidgets('shows the salon opening hours (SRS C5)', (tester) async {
      await pumpApp(tester);
      expect(find.text('10:00 AM – 12:00 PM'), findsOneWidget);
      expect(inCard('Aina Sofea', find.text('Gel Manicure')), findsOneWidget);
      expect(inCard('Aina Sofea', find.text('Confirmed')), findsOneWidget);
      expect(
        inCard('Nurul Izzah', find.text('Acrylic Extensions')),
        findsOneWidget,
      );
    });

    testWidgets('a customer with an allergy shows a warning with text', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(
        inCard('Nurul Izzah', find.text('Allergy: Latex')),
        findsOneWidget,
      );
      expect(inCard('Nurul Izzah', find.text('Shape: Coffin')), findsOneWidget);
    });

    testWidgets('yesterday shows a Completed and Cancelled booking', (
      tester,
    ) async {
      await pumpApp(tester);
      await _previous(tester);
      expect(find.textContaining('Today ·'), findsNothing);
      expect(inCard('Tan Mei Ling', find.text('Completed')), findsOneWidget);
      expect(inCard('Priya Raj', find.text('Cancelled')), findsOneWidget);
    });

    testWidgets('BR-02: yesterday\'s completed visit used a slot; the '
        'cancelled one did not', (tester) async {
      await pumpApp(tester);
      await _previous(tester);
      expect(find.text('4 of 5 slots free'), findsOneWidget);
    });

    testWidgets(
      'tomorrow: two Pending requests hold slots but are not listed',
      (tester) async {
        await pumpApp(tester);
        await _next(tester);
        expect(find.text('Priya Raj'), findsNothing);
        expect(find.text('Sarah Lim'), findsNothing);
        expect(find.text('No appointments'), findsOneWidget);
        expect(find.text('3 of 5 slots free'), findsOneWidget);
      },
    );

    testWidgets('a customer without an allergy shows no allergy badge', (
      tester,
    ) async {
      await pumpApp(tester);
      await _previous(tester);
      expect(
        inCard('Tan Mei Ling', find.textContaining('Allergy')),
        findsNothing,
      );
      expect(inCard('Priya Raj', find.text('Shape: Oval')), findsOneWidget);
    });

    testWidgets('stepping forward then back returns to today', (tester) async {
      await pumpApp(tester);
      await _next(tester);
      await _next(tester);
      await _previous(tester);
      await _previous(tester);
      expect(find.text('Today · ${formatDate(todayMyt())}'), findsOneWidget);
      expect(find.text('2 of 5 slots free'), findsOneWidget);
    });

    testWidgets('the date picker button is available', (tester) async {
      await pumpApp(tester);
      expect(find.byTooltip('Pick a date'), findsOneWidget);
    });

    testWidgets('tapping a card opens the appointment details screen', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.text('Aina Sofea'));
      await tester.pumpAndSettle();
      expect(find.text('Appointment detail'), findsOneWidget);
    });
  });
}
