import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_application_1/core/models/enums.dart';
import 'package:flutter_application_1/core/widgets/status_label.dart';
import 'package:flutter_application_1/theme/manis_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
}) => tester.pumpWidget(
  MaterialApp(
    theme: manisTheme(brightness),
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('NFR-03: status is shown as text, never colour alone', () {
    for (final status in AppointmentStatus.values) {
      testWidgets('appointment status ${status.label}', (tester) async {
        await _pump(tester, StatusLabel.appointment(status));
        expect(find.text(status.label), findsOneWidget);
      });
    }

    for (final status in DepositStatus.values) {
      testWidgets('deposit status ${status.label}', (tester) async {
        await _pump(tester, StatusLabel.deposit(status));
        expect(find.text(status.label), findsOneWidget);
      });
    }

    for (final level in StockLevel.values) {
      testWidgets('stock level ${level.label}', (tester) async {
        await _pump(tester, StatusLabel.stock(level));
        expect(find.text(level.label), findsOneWidget);
      });
    }
  });

  group('StatusLabel', () {
    testWidgets('shows free text for any tone', (tester) async {
      for (final tone in Tone.values) {
        await _pump(tester, StatusLabel('Tone ${tone.name}', tone: tone));
        expect(find.text('Tone ${tone.name}'), findsOneWidget);
      }
    });

    testWidgets('shows an icon only when one is given', (tester) async {
      await _pump(tester, const StatusLabel('Plain'));
      expect(find.byType(Icon), findsNothing);

      await _pump(
        tester,
        const StatusLabel(
          'Allergy: Acetone',
          tone: Tone.danger,
          icon: CupertinoIcons.exclamationmark_triangle,
        ),
      );
      expect(find.byType(Icon), findsOneWidget);
      expect(find.text('Allergy: Acetone'), findsOneWidget);
    });

    testWidgets('draws in the dark theme without errors', (tester) async {
      await _pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusLabel.appointment(AppointmentStatus.pending),
            StatusLabel.appointment(AppointmentStatus.confirmed),
            StatusLabel.appointment(AppointmentStatus.cancelled),
            StatusLabel.stock(StockLevel.low),
          ],
        ),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Cancelled'), findsOneWidget);
    });

    testWidgets('a long label wrpas inside a narrow space without overflow', (
      tester,
    ) async {
      await _pump(
        tester,
        const SizedBox(
          width: 120,
          child: StatusLabel('Allergy: Acetone and latex gloves'),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
