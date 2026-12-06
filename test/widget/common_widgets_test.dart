import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_application_1/core/widgets/async_view.dart';
import 'package:flutter_application_1/core/widgets/confirm_dialog.dart';
import 'package:flutter_application_1/core/widgets/readable.dart';
import 'package:flutter_application_1/theme/manis_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget home) => MaterialApp(
  theme: manisTheme(Brightness.light),
  home: Scaffold(body: home),
);

Widget _confirmButton(
  void Function(bool) onResult, {
  bool destructive = false,
}) => Builder(
  builder: (context) => TextButton(
    onPressed: () async {
      onResult(
        await confirmAction(
          context,
          title: 'Delete?',
          message: 'This cannot be undone.',
          confirmLabel: 'Delete',
          destructive: destructive,
        ),
      );
    },
    child: const Text('Open'),
  ),
);

void main() {
  group('AsyncView: loading, error and data states (SRS 3.1.1)', () {
    testWidgets('shows the data when it is ready', (tester) async {
      await tester.pumpWidget(
        _app(
          AsyncView<String>(
            value: const AsyncValue.data('hello'),
            onRetry: () {},
            builder: (s) => Text(s),
          ),
        ),
      );
      expect(find.text('hello'), findsOneWidget);
      expect(find.byType(CupertinoActivityIndicator), findsNothing);
    });

    testWidgets('shows a spinner while loading', (tester) async {
      await tester.pumpWidget(
        _app(
          AsyncView<String>(
            value: const AsyncValue.loading(),
            onRetry: () {},
            builder: (s) => Text(s),
          ),
        ),
      );
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
    });
    testWidgets('shows the error text and a Retry button on failure', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          AsyncView<String>(
            value: AsyncValue.error(Exception('boom'), StackTrace.empty),
            onRetry: () {},
            builder: (s) => Text(s),
          ),
        ),
      );
      expect(find.text("Exception: boom"), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
    });

    testWidgets('Retry calls onRetry once per tap', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        _app(
          AsyncView<String>(
            value: AsyncValue.error(Exception('boom'), StackTrace.empty),
            onRetry: () => retries++,
            builder: (s) => Text(s),
          ),
        ),
      );
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retries, 1);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retries, 2);
    });
  });

  group('EmptyState', () {
    testWidgets('shows the message', (tester) async {
      await tester.pumpWidget(_app(const EmptyState('No appointments')));
      expect(find.text('No appointments'), findsOneWidget);
    });

    testWidgets('shows the hint only when given', (tester) async {
      await tester.pumpWidget(_app(const EmptyState('No pending requests')));
      expect(find.text('Pull down to check for new requests.'), findsNothing);

      await tester.pumpWidget(
        _app(
          const EmptyState(
            'No pending requests',
            hint: 'Pull down to check for new requests.',
          ),
        ),
      );
      expect(find.text('Pull down to check for new requests.'), findsOneWidget);
    });
  });

  group('confrimAction (data-changing actions ask first)', () {
    testWidgets('returns true when the owner confirms', (tester) async {
      bool? answer;
      await tester.pumpWidget(_app(_confirmButton((r) => answer = r)));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Delete?'), findsOneWidget);
      expect(find.text('This cannot be undone.'), findsOneWidget);
      await tester.tap(find.widgetWithText(CupertinoDialogAction, 'Delete'));
      await tester.pumpAndSettle();
      expect(answer, isTrue);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
    });

    testWidgets('returns false on Cancel', (tester) async {
      bool? answer;
      await tester.pumpWidget(_app(_confirmButton((r) => answer = r)));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CupertinoDialogAction, 'Cancel'));
      await tester.pumpAndSettle();
      expect(answer, isFalse);
    });

    testWidgets('a normal action makes the confirm button the default', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_confirmButton((_) {})));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final confirm = tester.widget<CupertinoDialogAction>(
        find.widgetWithText(CupertinoDialogAction, 'Delete'),
      );
      expect(confirm.isDefaultAction, isTrue);
      expect(confirm.isDestructiveAction, isFalse);
    });

    testWidgets('a destructive action is red and Cancel is the default', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_confirmButton((_) {}, destructive: true)));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final confirm = tester.widget<CupertinoDialogAction>(
        find.widgetWithText(CupertinoDialogAction, 'Delete'),
      );
      final cancel = tester.widget<CupertinoDialogAction>(
        find.widgetWithText(CupertinoDialogAction, 'Cancel'),
      );
      expect(confirm.isDestructiveAction, isTrue);
      expect(cancel.isDefaultAction, isTrue);
    });
  });

  group('showSnack', () {
    testWidgets('shows the message', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showSnack(ScaffoldMessenger.of(context), 'Saved Top coat.'),
              child: const Text('Save'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Saved Top coat.'), findsOneWidget);
    });

    testWidgets('a new message replaces the old one', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () =>
                      showSnack(ScaffoldMessenger.of(context), 'First'),
                  child: const Text('one'),
                ),
                TextButton(
                  onPressed: () =>
                      showSnack(ScaffoldMessenger.of(context), 'Second'),
                  child: const Text('two'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('one'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('two'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Second'), findsOneWidget);
      expect(find.text('First'), findsNothing);
    });
  });

  group('Readable (iPad column)', () {
    Future<EdgeInsets> insetsAt(WidgetTester tester, double width) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late EdgeInsets seen;
      await tester.pumpWidget(
        MaterialApp(
          home: Readable(
            builder: (_, insets) {
              seen = insets;
              return const SizedBox();
            },
          ),
        ),
      );
      return seen;
    }

    testWidgets('a phone keeps the 16 dp gutter', (tester) async {
      expect((await insetsAt(tester, 390)).left, 16);
    });

    testWidgets('an iPad centres a 720 dp column', (tester) async {
      expect((await insetsAt(tester, 1000)).left, (1000 - readableWidth) / 2);
    });
  });
}
