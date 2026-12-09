import 'package:flutter_application_1/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers.dart';

void main() {
  testWidgets(
    'renders Figma header, Calendar/List switch, and grouped sections',
    (tester) async {
      await pumpApp(tester);
      expect(find.text('BY.CASHLYN / SALON SCHEDULE'), findsOneWidget);
      expect(find.text(formatMonth(todayMyt())), findsOneWidget);
      expect(find.text('Calendar'), findsOneWidget);
      expect(find.text('List'), findsOneWidget);
      expect(find.text('Bookings'), findsOneWidget);
      expect(find.text('Pending'), findsWidgets);
      expect(find.text('Free slots'), findsOneWidget);

      // Within Bookings, Confirmed appointments are in start time order.
      final first = tester.getTopLeft(find.text('10:00 AM – 12:00 PM')).dy;
      final second = tester.getTopLeft(find.text('4:00 PM – 7:00 PM')).dy;
      expect(first, lessThan(second));
      // Pending section sits below Bookings.
      final pendingTop = tester.getTopLeft(find.text('1:00 PM – 3:30 PM')).dy;
      expect(second, lessThan(pendingTop));
    },
  );

  testWidgets(
    'AC-09.3: allergy badge, nail shape, and hold status are visible',
    (tester) async {
      await pumpApp(tester);
      expect(
        inCard('Aina Sofea', find.text('Allergy: Acetone')),
        findsOneWidget,
      );
      expect(inCard('Aina Sofea', find.text('Shape: Almond')), findsOneWidget);
      expect(inCard('Tan Mei Ling', find.text('Pending')), findsOneWidget);
      expect(
        inCard('Tan Mei Ling', find.text('Slot not held')),
        findsOneWidget,
      );
    },
  );

  testWidgets('free slots count Pending and Confirmed against the cap', (
    tester,
  ) async {
    await pumpApp(tester);
    // Today: 2 Confirmed + 1 Pending.
    expect(find.text('2 of 5 slots free'), findsOneWidget);
  });

  testWidgets('empty day says "No appointments"', (tester) async {
    await pumpApp(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
    }
    expect(find.text('No appointments'), findsOneWidget);
    expect(find.text('5 of 5 slots free'), findsOneWidget);
  });

  testWidgets('List view loads the week schedule across days', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();

    // Today's Confirmed booking + another day's booking in the same week
    // (either yesterday or tomorrow always shares the Mon–Sun week with today).
    expect(find.text('Aina Sofea'), findsWidgets);
    final hasTomorrow = find.text('Sarah Lim').evaluate().isNotEmpty;
    final hasYesterday = find.text('Completed').evaluate().isNotEmpty;
    expect(hasTomorrow || hasYesterday, isTrue);
  });

  testWidgets(
    'UI-only slot management: add, view details, edit, and delete slot',
    (tester) async {
      await pumpApp(tester);

      // Add a custom free slot (flagged UI-only).
      final addBtn = find.widgetWithText(FilledButton, '+ Add slot');
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.text('New free slot'), findsOneWidget);
      expect(find.textContaining('UI-only'), findsWidgets);

      await tester.tap(find.widgetWithText(FilledButton, 'Add slot'));
      await tester.pumpAndSettle();

      // Open Manage slots and inspect the slot details.
      final manageBtn = find.text('Manage slots ›');
      await tester.ensureVisible(manageBtn);
      await tester.pumpAndSettle();
      await tester.tap(manageBtn);
      await tester.pumpAndSettle();

      expect(find.text('Open slots'), findsOneWidget);
      await tester.tap(find.text('View details ›').first);
      await tester.pumpAndSettle();

      expect(find.text('Slot details'), findsOneWidget);
      expect(find.text('Free slot'), findsOneWidget);

      // Delete slot confirmation dialog.
      await tester.tap(find.text('Delete slot'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this free slot?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete slot'));
      await tester.pumpAndSettle();

      expect(find.text('Open slots'), findsOneWidget);
    },
  );
}
