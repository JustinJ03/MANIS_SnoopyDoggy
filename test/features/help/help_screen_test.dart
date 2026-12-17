import 'package:flutter_application_1/core/theme/manis_theme.dart';
import 'package:flutter_application_1/screens/help/help_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget wrap(Widget child) =>
      MaterialApp(theme: manisTheme(Brightness.light), home: child);

  group('UI-10 HelpScreen', () {
    testWidgets('shows header and all five owner guide articles', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const HelpScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Help'), findsOneWidget);
      expect(find.text('OWNER GUIDE'), findsOneWidget);
      expect(find.text('How can I help?'), findsOneWidget);
      expect(
        find.text('Quick reference for managing by.cashlyn in MANIS.'),
        findsOneWidget,
      );

      for (final guide in helpGuides) {
        expect(find.text(guide.title), findsOneWidget);
        expect(find.text(guide.summary), findsOneWidget);
      }
    });

    testWidgets('tapping a guide opens HelpArticleScreen with steps and note', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const HelpScreen()));
      await tester.pumpAndSettle();

      final first = helpGuides.first;
      await tester.tap(find.text(first.title));
      await tester.pumpAndSettle();

      expect(find.byType(HelpArticleScreen), findsOneWidget);
      expect(find.text(first.title), findsOneWidget);
      expect(find.text(first.subtitle), findsOneWidget);

      for (final (i, step) in first.steps.indexed) {
        expect(find.text('${i + 1}'), findsOneWidget);
        expect(find.text(step.title), findsOneWidget);
        expect(find.text(step.description), findsOneWidget);
      }

      expect(find.text(first.noteTitle), findsOneWidget);
      expect(find.text(first.noteBody), findsOneWidget);
    });

    testWidgets('HelpArticleScreen renders in dark theme wuthout overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: manisTheme(Brightness.dark),
          home: HelpArticleScreen(article: helpGuides.last),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(helpGuides.last.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
