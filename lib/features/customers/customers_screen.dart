import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/repositories.dart';
import '../../core/models/customer.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/large_title_page.dart';
import '../../core/widgets/readable.dart';
import '../../core/widgets/status_label.dart';
import '../../theme/manis_theme.dart';

/// Empty or whitespace-only text from the API counts as missing.
String? present(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

/// Allergy (danger) and nail-shape labels, shared by list and profile.
List<Widget> profileLabels(CustomerProfile p) => [
  if (present(p.allergyAlert) case final a?)
    StatusLabel(
      'Allergy: $a',
      tone: Tone.danger,
      icon: CupertinoIcons.exclamationmark_triangle,
    ),
  if (present(p.preferredNailShape) case final s?) StatusLabel('Shape: $s'),
];

/// Matches name or phone, ignoring case, spaces and dashes.
bool matchesCustomer(Customer c, String query) {
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s-]'), '');
  final q = norm(query);
  return q.isEmpty ||
      norm(c.name).contains(q) ||
      norm(c.whatsappPhone).contains(q);
}

/// UI-06 Customer list with instant search (FR-11, NFR-01).
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(customersProvider);
    final text = Theme.of(context).textTheme;
    final list = [
      for (final c in value.value ?? const <Customer>[])
        if (matchesCustomer(c, _query)) c,
    ];
    return LargeTitlePage(
      title: 'Customers',
      body: Readable(
        builder: (context, insets) => PullToRefresh(
          onRefresh: () => ref.refresh(customersProvider.future),
          child: ListView.separated(
            padding: insets,
            physics: const AlwaysScrollableScrollPhysics(),
            // Row 0 is the search field; row 1 the loading/error/empty state
            // when nothing matches; otherwise one row per customer.
            itemCount:
                1 + (value.hasValue && list.isNotEmpty ? list.length : 1),
            separatorBuilder: (_, _) => const SizedBox(height: ManisSpace.s3),
            itemBuilder: (_, n) {
              if (n == 0) {
                return CupertinoSearchTextField(
                  placeholder: 'Search name or phone',
                  // 48 dp touch target (NFR-03); the stock field is 36 dp.
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    5.5,
                    17,
                    5.5,
                    17,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                );
              }
              if (!value.hasValue || list.isEmpty) {
                return AsyncView(
                  value: value,
                  onRetry: () => ref.invalidate(customersProvider),
                  builder: (_) => Center(
                    child: EmptyState(
                      _query.isEmpty ? 'No customers yet' : 'No matches',
                      hint: _query.isEmpty
                          ? 'Customers appear when they book on WhatsApp.'
                          : null,
                    ),
                  ),
                );
              }
              final c = list[n - 1];
              final labels = profileLabels(c.profile);
              return Card(
                clipBehavior: Clip.antiAlias,
                child: MergeSemantics(
                  child: Semantics(
                    button: true,
                    hint: 'Opens customer profile',
                    child: InkWell(
                      onTap: () => context.go('/customers/${c.customerId}'),
                      child: Padding(
                        padding: const EdgeInsets.all(ManisSpace.s4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name, style: text.titleSmall),
                            Text(c.whatsappPhone, style: text.bodySmall),
                            if (labels.isNotEmpty) ...[
                              const SizedBox(height: ManisSpace.s2),
                              Wrap(
                                spacing: ManisSpace.s2,
                                runSpacing: ManisSpace.s2,
                                children: labels,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
