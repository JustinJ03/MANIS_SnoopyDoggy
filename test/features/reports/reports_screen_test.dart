import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_application_1/core/data/mock/seed.dart';
import 'package:flutter_application_1/core/models/enums.dart';
import 'package:flutter_application_1/core/models/sale.dart';
import 'package:flutter_application_1/core/models/service.dart';
import 'package:flutter_application_1/features/reports/reports_screen.dart';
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
      ('Gel', 250.0, 4),
      ('Extensions', 230.0, 2),
      ('Nail art', 165.0, 2),
      ('Other', 50.0, 1), // service no longer in the catalogue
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

  test('FR-13: workbook lists every sale and the totals by type', () {
    final bytes = salesWorkbook(DateTime.utc(2026, 11), [
      _sale('svc-1', 60),
      _sale('svc-3', 120),
    ], seedServices());
    final rows = Excel.decodeBytes(bytes)['Sales'].rows;
    String? cell(List<Data?> row, int i) => row[i]?.value?.toString();
    expect(cell(rows.first, 0), 'MANIS sales - November 2026');
    final gel = rows.firstWhere((r) => cell(r, 1) == 'Gel Manicure');
    expect(cell(gel, 0), '2026-11-03 08:00');
    expect(cell(gel, 2), 'Gel');
    expect(cell(gel, 4), 'Cash');
    final total = rows.last;
    expect(cell(total, 0), 'Total');
    expect(cell(total, 1), '2');
    expect(num.parse(cell(total, 2)!), 180);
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
    expect(find.text('7 completed'), findsOneWidget);
    expect(find.text('Gel'), findsOneWidget);
    expect(find.text('RM 250.00 · 44%'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('RM 180.00'), findsOneWidget);
    expect(find.text('2 completed'), findsOneWidget);
  });

  testWidgets('Export to Excel shares the month as an .xlsx file', (
    tester,
  ) async {
    (Uint8List, String)? shared;
    await pumpApp(
      tester,
      overrides: [
        shareFileProvider.overrideWithValue(
          (bytes, name, _) async => shared = (bytes, name),
        ),
      ],
    );
    await goTab(tester, 'More');
    await tester.tap(find.text('Sales and reports'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Export to Excel'));
    await tester.tap(find.text('Export to Excel'));
    await tester.pumpAndSettle();

    final (bytes, name) = shared!;
    final now = DateTime.now();
    expect(
      name,
      'MANIS-sales-${now.year}-${now.month.toString().padLeft(2, '0')}.xlsx',
    );
    final rows = Excel.decodeBytes(bytes)['Sales'].rows;
    expect(rows.last.first?.value.toString(), 'Total');
  });
}
