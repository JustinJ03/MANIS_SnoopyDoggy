import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/repositories.dart';
import '../../core/models/sale.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/readable.dart';
import '../../theme/manis_theme.dart';
import 'sales_report.dart';

/// Opens the native share sheet; tests replace it.
typedef ShareFile = Future<void> Function(
  Uint8List bytes,
  String fileName,
  Rect origin,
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

/// UI-08 Sales & Reports: monthly revenue by service type (BR-10) and
/// Excel export through the share sheet (FR-13).
class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  late var _month = _first(todayMyt());
  var _exporting = false;

  static DateTime _first(DateTime d) => DateTime.utc(d.year, d.month);

  Future<void> _export(List<Sale> sales, BuildContext buttonContext) async {
    final messenger = ScaffoldMessenger.of(context);
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? Rect.zero
        : box.localToGlobal(Offset.zero) & box.size;
    final m = _month.month.toString().padLeft(2, '0');
    setState(() => _exporting = true);
    try {
      await ref.read(shareFileProvider)(
        Uint8List.fromList(salesWorkbook(_month, sales)),
        'MANIS-sales-${_month.year}-$m.xlsx',
        origin,
      );
    } catch (e) {
      showSnack(messenger, formatErrorMessage(e, "Couldn't export."));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final value = ref.watch(monthSalesProvider(_month));
    final isThisMonth = _month == _first(todayMyt());
    return Scaffold(
      appBar: AppBar(title: const Text('Sales')),
      body: Readable(
        builder: (context, insets) => PullToRefresh(
          onRefresh: () => ref.refresh(monthSalesProvider(_month).future),
          child: ListView(
            padding: insets,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(CupertinoIcons.chevron_left),
                    onPressed: () => setState(
                      () =>
                          _month = DateTime.utc(_month.year, _month.month - 1),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      formatMonth(_month),
                      textAlign: TextAlign.center,
                      style: text.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(CupertinoIcons.chevron_right),
                    onPressed: isThisMonth
                        ? null
                        : () => setState(
                            () => _month = DateTime.utc(
                              _month.year,
                              _month.month + 1,
                            ),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: ManisSpace.s4),
              AsyncView(
                value: value,
                onRetry: () => ref.invalidate(monthSalesProvider(_month)),
                builder: (sales) {
                  final total = sales.fold(0.0, (sum, s) => sum + s.amountRm);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Revenue', style: text.bodySmall),
                      Text(formatRm(total), style: text.headlineSmall),
                      Text(
                        '${sales.length} completed '
                        '${sales.length == 1 ? 'visit' : 'visits'}',
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: ManisSpace.s4),
                      if (sales.isEmpty)
                        const EmptyState('No sales this month')
                      else
                        for (final r in revenueByType(sales))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(r.serviceType),
                            subtitle: Text(
                              '${r.visits} ${r.visits == 1 ? 'visit' : 'visits'}',
                            ),
                            trailing: Text(
                              formatRm(r.totalRm),
                              style: text.titleSmall,
                            ),
                          ),
                      const SizedBox(height: ManisSpace.s4),
                      Builder(
                        builder: (buttonContext) => FilledButton.icon(
                          icon: const Icon(CupertinoIcons.share),
                          label: const Text('Export to Excel'),
                          onPressed: _exporting || sales.isEmpty
                              ? null
                              : () => _export(sales, buttonContext),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
