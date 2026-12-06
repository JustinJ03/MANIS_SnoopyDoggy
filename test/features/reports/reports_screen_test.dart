import 'package:flutter_application_1/core/data/mock/seed.dart';
import 'package:flutter_application_1/core/models/enums.dart';
import 'package:flutter_application_1/core/models/sale.dart';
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
  test('totals group by service, largest first, tail folded into Other', () {
    final services = seedServices();
    final rows = totalsByService([
      _sale('svc-1', 60),
      _sale('svc-1', 60),
      _sale('svc-1', 60),
      _sale('svc-3', 120),
      _sale('svc-2', 70),
      _sale('svc-4', 110),
      _sale('svc-5', 90),
      _sale('svc-6', 75),
      _sale('gone', 50),
    ], services);
    expect(rows.map((r) => r.name), [
      'Gel Manicure',
      'Acrylic Extensions',
      'Polygel Extensions',
      services.firstWhere((s) => s.serviceId == 'svc-5').name,
      services.firstWhere((s) => s.serviceId == 'svc-6').name,
      'Other',
    ]);
    expect(rows.first.count, 3);
    expect(rows.last.amountRm, 70 + 50); // Gel Pedicure + unknown service
  });

  test('CSV quotes cells that contain commas', () {
    final csv = salesCsv([_sale('x', 10)], const []);
    expect(csv.split('\n')[1], '2026-11-03 08:00,Other,10.00,Cash');
  });

  testWidgets('reports show the month total and service breakdown', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'More');
    await tester.tap(find.text('Sales and reports'));
    await tester.pumpAndSettle();

    // Seeded this month: 60+120+60+90+70+110+60.
    expect(find.text('RM 570.00'), findsOneWidget);
    expect(find.text('7 completed'), findsOneWidget);
    expect(find.text('Gel Manicure'), findsOneWidget);
    expect(find.text('RM 180.00 · 32%'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('RM 180.00'), findsOneWidget);
    expect(find.text('2 completed'), findsOneWidget);
  });
}
