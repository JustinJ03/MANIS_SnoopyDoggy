import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:excel/excel.dart' hide Border, BorderStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/repositories.dart';
import '../../core/models/enums.dart';
import '../../core/models/sale.dart';
import '../../core/models/service.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/readable.dart';
import '../../theme/manis_theme.dart';

/// Types beyond this many fold into "Other" so the breakdown stays legible.
const _maxRows = 5;

/// One row of the by-type breakdown.
class ServiceTotal {
  const ServiceTotal(this.name, this.amountRm, this.count);
  final String name;
  final double amountRm;
  final int count;
}

/// The sale's service type, or "Other" for an unknown or untyped service.
Map<String?, String> _typeOf(List<Service> services) => {
  for (final s in services)
    s.serviceId: s.serviceType.trim().isEmpty ? 'Other' : s.serviceType,
};

/// BR-10: sales grouped by service type, largest first, with the tail
/// folded into "Other" (UI-08). Pure, so it is unit-tested directly.
List<ServiceTotal> totalsByServiceType(
  List<Sale> sales,
  List<Service> services,
) {
  final types = _typeOf(services);
  final amount = <String, double>{}, count = <String, int>{};
  for (final s in sales) {
    final name = types[s.serviceId] ?? 'Other';
    amount[name] = (amount[name] ?? 0) + s.amountRm;
    count[name] = (count[name] ?? 0) + 1;
  }
  final rows = [
    for (final e in amount.entries) ServiceTotal(e.key, e.value, count[e.key]!),
  ]..sort((a, b) => b.amountRm.compareTo(a.amountRm));
  // "Other" always last, merged with the tail.
  final other = rows.where((r) => r.name == 'Other').toList();
  final named = rows.where((r) => r.name != 'Other').toList();
  final tail = [...named.skip(_maxRows), ...other];
  return [
    ...named.take(_maxRows),
    if (tail.isNotEmpty)
      ServiceTotal(
        'Other',
        tail.fold(0, (t, r) => t + r.amountRm),
        tail.fold(0, (t, r) => t + r.count),
      ),
  ];
}

/// FR-13: one month's sales as an .xlsx: every sale (MYT times), then the
/// BR-10 totals by service type.
List<int> salesWorkbook(
  DateTime mytMonth,
  List<Sale> sales,
  List<Service> services,
) {
  final names = {for (final s in services) s.serviceId: s.name};
  final types = _typeOf(services);
  final excel = Excel.createExcel();
  const sheetName = 'Sales';
  excel.rename(excel.getDefaultSheet()!, sheetName);
  final sheet = excel[sheetName];
  TextCellValue t(String s) => TextCellValue(s);

  sheet.appendRow([t('MANIS sales - ${formatMonth(mytMonth)}')]);
  sheet.appendRow([]);
  sheet.appendRow([
    t('Paid at (MYT)'),
    t('Service'),
    t('Service type'),
    t('Amount (RM)'),
    t('Payment method'),
  ]);
  for (final s in [...sales]..sort((a, b) => a.paidAt.compareTo(b.paidAt))) {
    sheet.appendRow([
      t(
        toMyt(s.paidAt).toIso8601String().substring(0, 16).replaceAll('T', ' '),
      ),
      t(names[s.serviceId] ?? 'Other'),
      t(types[s.serviceId] ?? 'Other'),
      DoubleCellValue(s.amountRm),
      t(s.paymentMethod?.label ?? ''),
    ]);
  }
  sheet.appendRow([]);
  sheet.appendRow([t('Service type'), t('Visits'), t('Revenue (RM)')]);
  for (final r in totalsByServiceType(sales, services)) {
    sheet.appendRow([
      t(r.name),
      IntCellValue(r.count),
      DoubleCellValue(r.amountRm),
    ]);
  }
  sheet.appendRow([
    t('Total'),
    IntCellValue(sales.length),
    DoubleCellValue(sales.fold(0.0, (sum, s) => sum + s.amountRm)),
  ]);
  return excel.encode()!;
}

/// Hands a file to the platform share sheet (save to Files, email, WhatsApp).
/// A provider so tests can capture the file instead of opening the sheet.
typedef ShareFile = Future<void> Function(
  Uint8List bytes,
  String fileName,
  Rect? origin,
);

final shareFileProvider = Provider<ShareFile>(
  (ref) =>
      (bytes, fileName, origin) => SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          fileNameOverrides: [fileName],
          // iPad anchors the share popover here.
          sharePositionOrigin: origin,
        ),
      ),
);

/// UI-08 Sales and reports (from `sales`).
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late var _month = mytMonthOf(DateTime.now());

  void _shift(int months) =>
      setState(() => _month = DateTime.utc(_month.year, _month.month + months));

  Future<void> _export(
    BuildContext button,
    List<Sale> sales,
    List<Service> services,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final box = button.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    final month = '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    try {
      await ref.read(shareFileProvider)(
        Uint8List.fromList(salesWorkbook(_month, sales, services)),
        'MANIS-sales-$month.xlsx',
        origin,
      );
    } catch (e) {
      showSnack(
        messenger,
        formatErrorMessage(e, "Couldn't export. Try again."),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isCurrent = _month == mytMonthOf(DateTime.now());
    final sales = ref.watch(monthSalesProvider(_month));
    final services = ref.watch(servicesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Sales and reports')),
      body: Readable(
        builder: (context, insets) => PullToRefresh(
          onRefresh: () => ref.refresh(monthSalesProvider(_month).future),
          child: ListView(
            padding: insets,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(CupertinoIcons.chevron_back),
                    onPressed: () => _shift(-1),
                  ),
                  Flexible(
                    child: Text(
                      formatMonth(_month),
                      textAlign: TextAlign.center,
                      style: text.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(CupertinoIcons.chevron_forward),
                    // No future months: nothing can be paid there yet.
                    onPressed: isCurrent ? null : () => _shift(1),
                  ),
                ],
              ),
              const SizedBox(height: ManisSpace.s3),
              if (!sales.hasValue || !services.hasValue)
                Padding(
                  padding: const EdgeInsets.only(top: ManisSpace.s8),
                  child: AsyncView(
                    value: sales.hasValue ? services : sales,
                    onRetry: () {
                      ref.invalidate(monthSalesProvider(_month));
                      ref.invalidate(servicesProvider);
                    },
                    builder: (_) => const SizedBox.shrink(),
                  ),
                )
              else
                ..._report(context, sales.requireValue, services.requireValue),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _report(
    BuildContext context,
    List<Sale> sales,
    List<Service> services,
  ) {
    final text = Theme.of(context).textTheme;
    final colors = ManisColors.of(context);
    final total = sales.fold<double>(0, (t, s) => t + s.amountRm);
    final byMethod = <PaymentMethod?, double>{};
    for (final s in sales) {
      byMethod[s.paymentMethod] = (byMethod[s.paymentMethod] ?? 0) + s.amountRm;
    }
    final rows = totalsByServiceType(sales, services);
    final top = rows.isEmpty
        ? 0.0
        : rows.map((r) => r.amountRm).reduce((a, b) => a > b ? a : b);

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(ManisSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: ManisSpace.s4,
                runSpacing: ManisSpace.s1,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total sales', style: text.bodySmall),
                      Text(formatRm(total), style: text.headlineMedium),
                    ],
                  ),
                  Text('${sales.length} completed', style: text.bodyMedium),
                ],
              ),
              if (byMethod.isNotEmpty) ...[
                const SizedBox(height: ManisSpace.s2),
                Text(
                  [
                    for (final m in [...PaymentMethod.values, null])
                      if (byMethod[m] case final v?)
                        '${m?.label ?? 'Other'} ${formatRm(v)}',
                  ].join(' · '),
                  style: text.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(
          top: ManisSpace.s6,
          bottom: ManisSpace.s2,
        ),
        child: Semantics(
          header: true,
          child: Text('By service type', style: text.titleMedium),
        ),
      ),
      if (rows.isEmpty)
        EmptyState('No sales in ${formatMonth(_month)}')
      else
        for (final r in rows)
          // One merged element per row so a screen reader reads the numbers,
          // not the bar.
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(bottom: ManisSpace.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(r.name, style: text.bodyMedium)),
                      const SizedBox(width: ManisSpace.s3),
                      Text(
                        '${formatRm(r.amountRm)} · '
                        '${(r.amountRm / total * 100).round()}%',
                        style: text.bodyMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: ManisSpace.s1),
                  // Bar length is relative to the largest type; the text
                  // above carries the exact share.
                  ExcludeSemantics(
                    child: LayoutBuilder(
                      builder: (_, box) => Container(
                        height: 8,
                        width: box.maxWidth,
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: colors.line,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Container(
                          width: top == 0
                              ? 0
                              : box.maxWidth * (r.amountRm / top),
                          decoration: BoxDecoration(
                            color: colors.wine,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    '${r.count} ${r.count == 1 ? 'visit' : 'visits'}',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ),
      const SizedBox(height: ManisSpace.s4),
      Builder(
        builder: (button) => FilledButton.icon(
          onPressed: sales.isEmpty
              ? null
              : () => _export(button, sales, services),
          icon: const Icon(CupertinoIcons.share),
          label: const Text('Export to Excel'),
        ),
      ),
    ];
  }
}
