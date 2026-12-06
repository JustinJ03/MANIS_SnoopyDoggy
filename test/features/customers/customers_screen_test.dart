import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers.dart';

void main() {
  testWidgets('lists every customer and filters by name or number', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Customers');
    expect(find.text('5 of 5 customers'), findsOneWidget);
    for (final name in [
      'Aina Sofea',
      'Nurul Izzah',
      'Priya Raj',
      'Sarah Lim',
      'Tan Mei Ling',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(inCard('Aina Sofea', find.text('Allergy: Acetone')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'priya');
    await tester.pumpAndSettle();
    expect(find.text('1 of 5 customers'), findsOneWidget);
    expect(find.text('Aina Sofea'), findsNothing);

    await tester.enterText(find.byType(TextField), '6705');
    await tester.pumpAndSettle();
    expect(find.text('Sarah Lim'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No customers match "nobody"'), findsOneWidget);
  });

  testWidgets('profile shows customer_profiles details and visits', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Customers');
    await tester.tap(find.text('Tan Mei Ling'));
    await tester.pumpAndSettle();

    expect(find.text('+60123456702'), findsOneWidget);
    expect(find.text('Square'), findsOneWidget);
    expect(find.text('No known allergies'), findsOneWidget);
    // apt-6 (Gel Pedicure, yesterday) is completed; apt-2 is today.
    expect(find.text('Gel Pedicure'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('edit notes saves the profile everywhere', (tester) async {
    await pumpApp(tester);
    await goTab(tester, 'Customers');
    await tester.tap(find.text('Sarah Lim'));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet.'), findsOneWidget);

    await tester.tap(find.text('Edit notes'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Almond');
    await tester.enterText(fields.at(1), 'Latex');
    await tester.enterText(fields.at(2), 'Prefers nude colours.');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Saved notes for Sarah Lim.'), findsOneWidget);
    expect(find.text('Allergy alert'), findsOneWidget);
    expect(find.text('Latex'), findsOneWidget);
    expect(find.text('Almond'), findsOneWidget);
    expect(find.text('Prefers nude colours.'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(inCard('Sarah Lim', find.text('Allergy: Latex')), findsOneWidget);
  });
}
