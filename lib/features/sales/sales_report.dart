import 'package:excel/excel.dart';

import '../../core/models/sale.dart';
import '../../core/utils/formatters.dart';

typedef TypeRevenue = ({String serviceType, int visits, double totalRm});

/// BR-10: revenue per service type, highest first.
List<TypeRevenue> revenueByType(Iterable<Sale> sales) {
  final visits = <String, int>{}, totals = <String, double>{};
  for (final s in sales) {
    final type = s.serviceType.isEmpty ? 'Other' : s.serviceType;
    visits[type] = (visits[type] ?? 0) + 1;
    totals[type] = (totals[type] ?? 0) + s.amountRm;
  }
  return [
    for (final t in totals.keys)
      (serviceType: t, visits: visits[t]!, totalRm: totals[t]!),
  ]..sort((a, b) => b.totalRm.compareTo(a.totalRm));
}

/// FR-13: one month's sales as an .xlsx: every sale, then the BR-10 summary.
List<int> salesWorkbook(DateTime mytMonth, List<Sale> sales) {
  final excel = Excel.createExcel();
  const name = 'Sales';
  excel.rename(excel.getDefaultSheet()!, name);
  final sheet = excel[name];
  TextCellValue t(String s) => TextCellValue(s);

  sheet.appendRow([t('MANIS sales - ${formatMonth(mytMonth)}')]);
  sheet.appendRow([]);
  sheet.appendRow([
    t('Date'),
    t('Appointment'),
    t('Service type'),
    t('Amount (RM)'),
  ]);
  for (final s in [...sales]..sort((a, b) => a.soldAt.compareTo(b.soldAt))) {
    sheet.appendRow([
      t(formatDate(mytDayOf(s.soldAt))),
      t(s.appointmentId),
      t(s.serviceType),
      DoubleCellValue(s.amountRm),
    ]);
  }
  sheet.appendRow([]);
  sheet.appendRow([t('Service type'), t('Visits'), t('Revenue (RM)')]);
  for (final r in revenueByType(sales)) {
    sheet.appendRow([
      t(r.serviceType),
      IntCellValue(r.visits),
      DoubleCellValue(r.totalRm),
    ]);
  }
  sheet.appendRow([
    t('Total'),
    IntCellValue(sales.length),
    DoubleCellValue(sales.fold(0.0, (sum, s) => sum + s.amountRm)),
  ]);
  return excel.encode()!;
}
