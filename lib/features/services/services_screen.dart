import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/repositories.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/readable.dart';
import '../../core/widgets/status_label.dart';
import '../../theme/manis_theme.dart';

/// UI-07 Service management (FR-05, FR-06, BR-15).
class ServicesScreen extends ConsumerWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final online = ref.watch(onlineProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Services'),
        actions: [
          IconButton(
            tooltip: 'Add service',
            icon: const Icon(CupertinoIcons.plus),
            onPressed: online ? () => context.go('/more/services/new') : null,
          ),
        ],
      ),
      body: AsyncView(
        value: ref.watch(servicesProvider),
        onRetry: () => ref.invalidate(servicesProvider),
        builder: (all) {
          final types = {for (final s in all) s.serviceType};
          return Readable(
            builder: (_, insets) => PullToRefresh(
              onRefresh: () => ref.refresh(servicesProvider.future),
              child: ListView(
                padding: insets,
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (all.isEmpty)
                    EmptyState(
                      'No services yet',
                      hint: ref.watch(usingMockDataProvider)
                          ? 'Tap + to add one.'
                          // RLS on `services` is admin-only: a non-admin
                          // account reads an empty table, not an error.
                          : 'Tap + to add one. If services exist in Supabase, '
                                'this account needs the admin role to see them. '
                                'Pull down to refresh.',
                    ),
                  for (final type in types) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        top: ManisSpace.s4,
                        bottom: ManisSpace.s2,
                      ),
                      child: Semantics(
                        header: true,
                        child: Text(
                          type.isEmpty ? 'Other' : type,
                          style: text.titleSmall,
                        ),
                      ),
                    ),
                    for (final s in all.where((s) => s.serviceType == type))
                      Card(
                        child: ListTile(
                          title: Text(s.name),
                          subtitle: Text(
                            '${formatRm(s.priceRm)} · ${s.durationMax} min',
                          ),
                          trailing: StatusLabel(
                            s.isActive ? 'Active' : 'Inactive',
                            tone: s.isActive ? Tone.success : Tone.neutral,
                          ),
                          onTap: () =>
                              context.go('/more/services/${s.serviceId}'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
