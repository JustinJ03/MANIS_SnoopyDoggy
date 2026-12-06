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

/// A profile field worth showing: null for missing or blank text.
String? present(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();

/// UI-06 Customers: every customer, searchable by name or WhatsApp number.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  var _query = '';

  bool _matches(Customer c) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = q.replaceAll(RegExp(r'\D'), '');
    return c.name.toLowerCase().contains(q) ||
        (digits.isNotEmpty &&
            c.whatsappPhone.replaceAll(RegExp(r'\D'), '').contains(digits));
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(customersProvider);
    final all = value.value;
    final shown = [
      for (final c in all ?? const <Customer>[])
        if (_matches(c)) c,
    ];
    return LargeTitlePage(
      title: 'Customers',
      body: Readable(
        builder: (context, insets) => PullToRefresh(
          onRefresh: () => ref.refresh(customersProvider.future),
          child: ListView(
            padding: insets,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search name or WhatsApp number',
                  prefixIcon: Icon(CupertinoIcons.search),
                ),
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: ManisSpace.s3),
              if (all == null)
                Padding(
                  padding: const EdgeInsets.only(top: ManisSpace.s8),
                  child: AsyncView(
                    value: value,
                    onRetry: () => ref.invalidate(customersProvider),
                    builder: (_) => const SizedBox.shrink(),
                  ),
                )
              else if (all.isEmpty)
                const EmptyState(
                  'No customers yet',
                  hint: 'Customers appear here after they message the bot.',
                )
              else if (shown.isEmpty)
                EmptyState('No customers match "${_query.trim()}"')
              else ...[
                Text(
                  '${shown.length} of ${all.length} customers',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: ManisSpace.s2),
                for (final c in shown) ...[
                  _CustomerCard(c, key: ValueKey(c.customerId)),
                  const SizedBox(height: ManisSpace.s3),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard(this.customer, {super.key});
  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final allergy = present(customer.profile.allergyAlert);
    final shape = present(customer.profile.preferredNailShape);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          hint: 'Opens customer profile',
          child: InkWell(
            onTap: () => context.go('/customers/${customer.customerId}'),
            child: Padding(
              padding: const EdgeInsets.all(ManisSpace.s4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(customer.name, style: text.titleSmall),
                        if (customer.whatsappPhone.isNotEmpty &&
                            customer.whatsappPhone != customer.name)
                          Text(customer.whatsappPhone, style: text.bodySmall),
                        if (allergy != null || shape != null) ...[
                          const SizedBox(height: ManisSpace.s2),
                          Wrap(
                            spacing: ManisSpace.s2,
                            runSpacing: ManisSpace.s2,
                            children: [
                              if (allergy != null)
                                StatusLabel(
                                  'Allergy: $allergy',
                                  tone: Tone.danger,
                                  icon: CupertinoIcons.exclamationmark_triangle,
                                ),
                              if (shape != null) StatusLabel('Shape: $shape'),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(CupertinoIcons.chevron_forward),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
