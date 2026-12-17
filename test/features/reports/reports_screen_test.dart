import 'package:flutter/services.dart';
import 'package:flutter_application_1/repositories/mock/seed.dart';
import 'package:flutter_application_1/models/enums.dart';
import 'package:flutter_application_1/models/sale.dart';
import 'package:flutter_application_1/models/service.dart';
import 'package:flutter_application_1/screens/reports/reports_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

Sale _sale(String service, double rm) => Sale(
  saleId: 's',
  appointmentId: 'a',
  serviceId: service,
  amountRm: rm,
  paymentMethod: PaymentMethod.cash,
  paidAt: DateTime.utc(2026, 11, 3),
);

void main() {
  test('BR-10: totals group by service type, largest first, unknown last', () {
    final rows = totalsByServiceType([
      _sale('svc-1', 60),
      _sale('svc-1', 60),
      _sale('svc-1', 60),
      _sale('svc-3', 120),
      _sale('svc-2', 70),
      _sale('svc-4', 110),
      _sale('svc-5', 90),
      _sale('svc-6', 75),
      _sale('gone', 50),
    ], seedServices());
    expect(rows.map((r) => (r.name, r.amountRm, r.count)), [
      ('Manicure', 575.0, 7),
      ('Pedicure', 70.0, 1),
      ('Other', 50.0, 1),
    ]);
  });

  test('more than five types fold the smallest into Other', () {
    final services = [
      for (var i = 1; i <= 7; i++)
        Service(
          serviceId: 's$i',
          name: 'S$i',
          serviceType: 'Type $i',
          priceRm: 10,
          durationMax: 60,
          isActive: true,
        ),
    ];
    final rows = totalsByServiceType([
      for (var i = 1; i <= 7; i++) _sale('s$i', i * 10.0),
    ], services);
    expect(rows.map((r) => r.name), [
      'Type 7',
      'Type 6',
      'Type 5',
      'Type 4',
      'Type 3',
      'Other',
    ]);
    expect(rows.last.amountRm, 10 + 20);
  });

  test('FR-13: CSV has one row per sale with service and type', () {
    final csv = salesCsv([_sale('svc-1', 60), _sale('x', 10)], seedServices());
    expect(csv.split('\n'), [
      'Paid at (MYT),Service,Service type,Amount (RM),Payment method',
      '2026-11-03 08:00,Gel Manicure,Manicure,60.00,Cash',
      '2026-11-03 08:00,Other,Other,10.00,Cash', // service not in catalogue
      '',
    ]);
  });

  test('CSV quotes cells that contain commas', () {
    final services = [
      const Service(
        serviceId: 'c',
        name: 'Gel, French',
        serviceType: 'Manicure',
        priceRm: 70,
        durationMax: 90,
        isActive: true,
      ),
    ];
    expect(
      salesCsv([_sale('c', 70)], services).split('\n')[1],
      '2026-11-03 08:00,"Gel, French",Manicure,70.00,Cash',
    );
  });

  testWidgets('reports show the month total and service type breakdown', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'More');
    await tester.tap(find.text('Sales and reports'));
    await tester.pumpAndSettle();

    // Seeded this month: 60+120+60+90+70+110+60.
    expect(find.text('RM 570.00'), findsOneWidget);
    expect(find.text('Completed appointments'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    // No month-wide cancelled query yet: shown as "—", never a made-up number.
    expect(find.text('Cancelled appointments'), findsOneWidget);
    expect(find.text('Total expenses'), findsOneWidget);
    expect(find.text('Total net profit'), findsOneWidget);
    expect(find.text('By services'), findsOneWidget);
    expect(find.text('Manicure · 6'), findsOneWidget);
    expect(find.text('RM 500.00'), findsOneWidget);
    expect(find.text('Pedicure · 1'), findsOneWidget);
    expect(find.text('RM 70.00'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('RM 180.00'), findsWidgets);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('Export to Excel copies the month as CSV', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await pumpApp(tester);
    await goTab(tester, 'More');
    await tester.tap(find.text('Sales and reports'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Export to Excel (copy CSV)'));
    await tester.tap(find.text('Export to Excel (copy CSV)'));
    await tester.pumpAndSettle();

    expect(
      find.text('Copied 7 sales as CSV. Paste into Excel.'),
      findsOneWidget,
    );
    expect(copied!.trim().split('\n'), hasLength(1 + 7));
  });
}
