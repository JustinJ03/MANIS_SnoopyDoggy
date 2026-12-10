import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/enums.dart';
import '../../models/sale.dart';
import '../../models/service.dart';
import '../../providers/data_providers.dart';
import '../../screens/auth/auth_widgets.dart'
    show authPanel, authPanelRule, authPanelText;
import '../../widgets/async_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/readable.dart';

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

/// FR-13: CSV for Excel, one row per sale, MYT dates.
String salesCsv(List<Sale> sales, List<Service> services) {
  final names = {for (final s in services) s.serviceId: s.name};
  final types = _typeOf(services);
  String cell(String v) =>
      v.contains(RegExp(r'[",\n]')) ? '"${v.replaceAll('"', '""')}"' : v;
  final lines = [
    'Paid at (MYT),Service,Service type,Amount (RM),Payment method',
    for (final s in sales)
      [
        toMyt(s.paidAt).toIso8601String().substring(0, 16).replaceAll('T', ' '),
        names[s.serviceId] ?? 'Other',
        types[s.serviceId] ?? 'Other',
        s.amountRm.toStringAsFixed(2),
        s.paymentMethod?.label ?? '',
      ].map(cell).join(','),
  ];
  return '${lines.join('\n')}\n';
}

/// UI-08 Sales and reports (`4:224`, `268:1436`, `268:1509`, `268:1582`).
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late var _month = mytMonthOf(DateTime.now());

  void _shift(int months) =>
      setState(() => _month = DateTime.utc(_month.year, _month.month + months));

  Future<void> _export(List<Sale> sales, List<Service> services) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: salesCsv(sales, services)));
    showSnack(
      messenger,
      'Copied ${sales.length} sales as CSV. Paste into Excel.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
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
              Text('MONTHLY SALES LEDGER', style: text.labelSmall),
              const SizedBox(height: ManisSpace.s1),
              Text(
                'Review monthly finances and appointment activity.',
                style: text.bodySmall?.copyWith(fontSize: 13),
              ),
              const SizedBox(height: ManisSpace.s3),
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: 'Previous month',
                    style: IconButton.styleFrom(
                      foregroundColor: c.action,
                      side: BorderSide(color: c.lineStrong),
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(CupertinoIcons.chevron_back, size: 18),
                    onPressed: () => _shift(-1),
                  ),
                  Expanded(
                    child: Text(
                      formatMonth(_month),
                      textAlign: TextAlign.center,
                      style: text.titleSmall?.copyWith(fontSize: 16),
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'Next month',
                    style: IconButton.styleFrom(
                      foregroundColor: c.action,
                      side: BorderSide(color: c.lineStrong),
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(CupertinoIcons.chevron_forward, size: 18),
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
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: authPanel,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TOTAL REVENUE',
              style: text.labelSmall?.copyWith(
                color: authPanelText,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: ManisSpace.s1),
            Text(
              formatRm(total),
              style: text.displayMedium?.copyWith(
                color: Colors.white,
                fontSize: 32,
              ),
            ),
            const SizedBox(height: ManisSpace.s3),
            const Divider(color: authPanelRule, height: 1),
            const SizedBox(height: ManisSpace.s3),
            if (byMethod.isNotEmpty)
              Text(
                [
                  for (final m in [...PaymentMethod.values, null])
                    if (byMethod[m] case final v?)
                      '${m?.label ?? 'Other'} ${formatRm(v)}',
                ].join(' · '),
                style: text.bodySmall?.copyWith(color: authPanelText),
              ),
            const SizedBox(height: 4),
            Text(
              'Expenses & net profit: UI-only (expenses table not in Supabase)',
              style: text.bodySmall?.copyWith(color: authPanelText),
            ),
          ],
        ),
      ),
      const SizedBox(height: ManisSpace.s3),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(ManisSpace.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Appointments',
                style: text.titleSmall?.copyWith(fontSize: 17),
              ),
              const SizedBox(height: ManisSpace.s2),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: ManisSpace.s3,
                runSpacing: ManisSpace.s1,
                children: [
                  Text('Completed appointments', style: text.bodySmall),
                  Text(
                    '${sales.length} completed',
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: ManisSpace.s3),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(ManisSpace.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'By service type',
                  style: text.titleSmall?.copyWith(fontSize: 17),
                ),
              ),
              const SizedBox(height: ManisSpace.s3),
              if (rows.isEmpty)
                EmptyState('No sales in ${formatMonth(_month)}')
              else
                for (final r in rows)
                  MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: ManisSpace.s3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: ManisSpace.s2,
                            runSpacing: 2,
                            children: [
                              Text(r.name, style: text.bodyMedium),
                              Text(
                                '${formatRm(r.amountRm)} · '
                                '${(r.amountRm / total * 100).round()}%',
                                style: text.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ExcludeSemantics(
                            child: LayoutBuilder(
                              builder: (_, box) => Container(
                                height: 6,
                                width: box.maxWidth,
                                alignment: Alignment.centerLeft,
                                decoration: BoxDecoration(
                                  color: colors.line,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Container(
                                  width: top == 0
                                      ? 0
                                      : box.maxWidth * (r.amountRm / top),
                                  decoration: BoxDecoration(
                                    color: colors.action,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${r.count} ${r.count == 1 ? 'visit' : 'visits'}',
                            style: text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
      const SizedBox(height: ManisSpace.s4),
      FilledButton.icon(
        onPressed: sales.isEmpty ? null : () => _export(sales, services),
        icon: const Icon(CupertinoIcons.doc_on_clipboard),
        label: const Text('Export to Excel (copy CSV)'),
      ),
      const SizedBox(height: ManisSpace.s2),
      Text(
        'The workbook CSV includes the service breakdown and revenue total.',
        textAlign: TextAlign.center,
        style: text.bodySmall,
      ),
    ];
  }
}
