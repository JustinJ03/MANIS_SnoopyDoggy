import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers.dart';

const wine = 'Gel polish – Wine Red';
const base = 'Base coat';
const remover = 'Acetone-free remover';

Future<void> openInventory(WidgetTester tester) async {
  await pumpApp(tester);
  await goTab(tester, 'Inventory');
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('stepping down to the reorder level shows Low stock', (
    tester,
  ) async {
    await openInventory(tester);
    expect(inCard(wine, find.text('In stock')), findsOneWidget);
    await tester.tap(find.byTooltip('Use one $wine'));
    await tester.pumpAndSettle();
    expect(inCard(wine, find.text('Low stock')), findsOneWidget);
    expect(find.text('Saved $wine: 2 bottles.'), findsOneWidget);
  });

  testWidgets('AC-07.3: cannot go below 0', (tester) async {
    await openInventory(tester);
    // Stepper is disabled at 0 …
    expect(
      tester
          .widget<IconButton>(
            inCard(
              remover,
              find.widgetWithIcon(IconButton, CupertinoIcons.minus),
            ),
          )
          .onPressed,
      isNull,
    );
    // … and the edit dialog rejects negatives.

    await tester.tap(find.byTooltip('Edit $base'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Quantity'),
      '-1',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot be below 0.'), findsOneWidget);
  });

  testWidgets('editing an item changes its name, unit and numbers', (
    tester,
  ) async {
    await openInventory(tester);
    await tester.tap(find.byTooltip('Edit $base'));
    await tester.pumpAndSettle();
    // Fields start with the current values.
    expect(find.widgetWithText(TextFormField, base), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name'),
      'Base gel',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Unit (e.g. bottle, pack)'),
      'jar',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Quantity'), '4');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Reorder level'),
      '1',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Saved Base gel: 4 jars.'), findsOneWidget);
    expect(find.text(base), findsNothing);
    expect(
      inCard('Base gel', find.text('4 jars · reorder at 1')),
      findsOneWidget,
    );
  });

  testWidgets('editing rejects a blank name or unit', (tester) async {
    await openInventory(tester);
    await tester.tap(find.byTooltip('Edit $base'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), ' ');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Unit (e.g. bottle, pack)'),
      '',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Required.'), findsNWidgets(2));
  });

  testWidgets('Low stock filter shows only low and out-of-stock items', (
    tester,
  ) async {
    await openInventory(tester);
    final control = find.byType(CupertinoSlidingSegmentedControl<bool>);
    final rect = tester.getRect(control);
    await tester.tapAt(Offset(rect.right - 40, rect.center.dy));
    await tester.pumpAndSettle();
    expect(find.text(base), findsOneWidget);
    expect(find.text(remover), findsOneWidget);
    expect(find.text('Top coat'), findsNothing);
  });

  testWidgets('adding an item puts it in the list', (tester) async {
    await openInventory(tester);
    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    // Name and unit are required.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Required.'), findsNWidgets(2));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name'),
      'Cuticle oil',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Unit (e.g. bottle, pack)'),
      'bottle',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Quantity'), '1');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Reorder level'),
      '2',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Saved Cuticle oil: 1 bottle.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cuticle oil'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(inCard('Cuticle oil', find.text('Low stock')), findsOneWidget);
  });

  testWidgets('AC-08.3: restocking clears the Low stock label', (tester) async {
    await openInventory(tester);
    expect(inCard(base, find.text('Low stock')), findsOneWidget);
    await tester.tap(find.byTooltip('Add one $base'));
    await tester.pumpAndSettle();
    expect(inCard(base, find.text('In stock')), findsOneWidget);
  });
}
