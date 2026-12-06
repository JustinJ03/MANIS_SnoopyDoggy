import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/repositories.dart';
import '../../core/models/enums.dart';
import '../../core/models/service.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/readable.dart';
import '../../theme/manis_theme.dart';
import 'customers_screen.dart';

/// UI-06 Customer profile: allergy, nail shape, remarks, design photos and
/// past visits (FR-11).
class CustomerProfileScreen extends ConsumerWidget {
  const CustomerProfileScreen({super.key, required this.customerId});
  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customers = ref.watch(customersProvider);
    final customer = [
      for (final c in customers.value ?? const [])
        if (c.customerId == customerId) c,
    ].firstOrNull;
    final text = Theme.of(context).textTheme;

    Widget heading(String s) => Padding(
      padding: const EdgeInsets.only(top: ManisSpace.s6, bottom: ManisSpace.s2),
      child: Semantics(header: true, child: Text(s, style: text.titleSmall)),
    );

    return Scaffold(
      appBar: AppBar(title: Text(customer?.name ?? 'Customer')),
      body: customer == null
          ? AsyncView(
              value: customers,
              onRetry: () => ref.invalidate(customersProvider),
              builder: (_) =>
                  const Center(child: EmptyState('Customer not found')),
            )
          : Readable(
              builder: (context, insets) => ListView(
                padding: insets,
                children: [
                  Text(customer.whatsappPhone, style: text.bodyMedium),
                  const SizedBox(height: ManisSpace.s2),
                  Wrap(
                    spacing: ManisSpace.s2,
                    runSpacing: ManisSpace.s2,
                    children: profileLabels(customer.profile),
                  ),
                  heading('Treatment remarks'),
                  Text(
                    present(customer.profile.treatmentNotes) ?? 'None recorded',
                    style: text.bodyMedium,
                  ),
                  heading('Design photos'),
                  AsyncView(
                    value: ref.watch(customerDesignsProvider(customerId)),
                    onRetry: () =>
                        ref.invalidate(customerDesignsProvider(customerId)),
                    builder: (designs) => designs.isEmpty
                        ? Text('No designs yet', style: text.bodySmall)
                        : Wrap(
                            spacing: ManisSpace.s3,
                            runSpacing: ManisSpace.s3,
                            children: [for (final d in designs) _Photo(d)],
                          ),
                  ),
                  heading('Past visits'),
                  AsyncView(
                    value: ref.watch(customerBookingsProvider(customerId)),
                    onRetry: () =>
                        ref.invalidate(customerBookingsProvider(customerId)),
                    builder: (bookings) {
                      final visits = [
                        for (final b in bookings.reversed)
                          if (b.appointment.status ==
                              AppointmentStatus.completed)
                            b,
                      ];
                      if (visits.isEmpty) {
                        return Text(
                          'No completed visits yet',
                          style: text.bodySmall,
                        );
                      }
                      return Column(
                        children: [
                          for (final b in visits)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(b.service.name),
                              subtitle: Text(
                                formatDate(mytDayOf(b.appointment.startAt)),
                              ),
                              trailing: Text(formatRm(b.service.priceRm)),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }
}

/// A design thumbnail. Decoded at thumbnail size to save memory and data
/// (FR-SUS-01); falls back to the title when there is no image.
class _Photo extends StatelessWidget {
  const _Photo(this.design);
  final Design design;

  static const _size = 96.0;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final fallback = Container(
      color: c.line,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(ManisSpace.s2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(CupertinoIcons.photo),
          Text(
            design.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
    return Semantics(
      image: true,
      label: 'Design: ${design.title}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ManisRadius.md),
        child: SizedBox.square(
          dimension: _size,
          child: ExcludeSemantics(
            child: design.imageUrl.isEmpty
                ? fallback
                : Image.network(
                    design.imageUrl,
                    fit: BoxFit.cover,
                    cacheWidth: (_size * MediaQuery.devicePixelRatioOf(context))
                        .round(),
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}
