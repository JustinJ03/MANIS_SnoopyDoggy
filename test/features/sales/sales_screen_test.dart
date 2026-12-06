import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_application_1/core/models/sale.dart';
import 'package:flutter_application_1/features/sales/sales_report.dart';
import 'package:flutter_application_1/features/sales/sales_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

Sale sale(String type, double rm, [int day = 1]) => Sale(
  saleId: 's$day$type',
  appointmentId: 'apt-$day',
  serviceType: type,
  amountRm: rm,
  soldAt: DateTime.utc(2026, 12, day, 4),
);

void main() {
  test('BR-10: revenue groups by service type, highest first', () {
    final r = revenueByType([
      sale('Gel', 60),
      sale('Extensions', 120, 2),
      sale('Gel', 70, 3),
    ]);
    expect(r.map((x) => (x.serviceType, x.visits, x.totalRm)), [
      ('Gel', 2, 130.0),
      ('Extensions', 1, 120.0),
    ]);
  });

  test('FR-13: workbook lists every sale and the totals', () {
    final bytes = salesWorkbook(DateTime.utc(2026, 12), [
      sale('Gel', 60),
      sale('Nail art', 90, 2),
    ]);
    final rows = Excel.decodeBytes(bytes)['Sales'].rows;
    String? cell(List<Data?> row, int i) => row[i]?.value?.toString();
    expect(cell(rows.first, 0), 'MANIS sales - Dec 2026');
    expect(rows.where((r) => cell(r, 2) == 'Gel'), hasLength(1));
    final total = rows.last;
    expect(cell(total, 0), 'Total');
    expect(cell(total, 1), '2');
    expect(num.parse(cell(total, 2)!), 150);
  });

  testWidgets('completed visit shows in this month and exports', (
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
    await tester.tap(cardOf('Nurul Izzah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark completed'));
    await tester.pumpAndSettle();
    await tapAlert(tester, 'Mark completed');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await goTab(tester, 'More');
    await tester.tap(find.text('Sales'));
    await tester.pumpAndSettle();
    expect(find.text('Extensions'), findsOneWidget);
    expect(find.text('RM 120.00'), findsOneWidget);

    await tester.tap(find.text('Export to Excel'));
    await tester.pumpAndSettle();
    expect(shared, isNotNull);
    expect(shared!.$2, matches(RegExp(r'^MANIS-sales-\d{4}-\d{2}\.xlsx$')));
    expect(Excel.decodeBytes(shared!.$1).tables.keys, contains('Sales'));
  });
}
