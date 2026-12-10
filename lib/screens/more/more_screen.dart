import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../providers/auth_controller.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/readable.dart';

/// NAV · More (`4:275`) and UI-12 Log out confirmation (`187:9`).
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: Readable(
        builder: (_, insets) => ListView(
          padding: insets,
          children: [
            Text('SALON TOOLS', style: text.labelSmall),
            const SizedBox(height: ManisSpace.s1),
            Text('Manage by.cashlyn', style: text.displayMedium),
            const SizedBox(height: ManisSpace.s1),
            Text(
              'Open the tools you use to run the salon.',
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ManisSpace.s3),
            _MoreToolCard(
              title: 'Services',
              subtitle: 'Edit services, prices, and durations',
              onTap: () => context.go('/more/services'),
            ),
            const SizedBox(height: ManisSpace.s3),
            _MoreToolCard(
              title: 'Sales and reports',
              subtitle: 'View your ledger and export monthly sales',
              onTap: () => context.go('/more/reports'),
            ),
            const SizedBox(height: ManisSpace.s3),
            _MoreToolCard(
              title: 'Bot Logs & FAQ',
              subtitle: 'Review replies and update answers',
              onTap: () => context.go('/more/assistant'),
            ),
            const SizedBox(height: ManisSpace.s3),
            _MoreToolCard(
              title: 'Help',
              subtitle: 'Read quick guides for salon tasks',
              onTap: () => context.go('/more/help'),
            ),
            const SizedBox(height: ManisSpace.s3),
            _MoreToolCard(
              title: 'Log out',
              subtitle: 'End your owner session',
              titleColor: c.action,
              onTap: () async {
                final ok = await confirmAction(
                  context,
                  title: 'Log out?',
                  message:
                      'You will return to the welcome screen and need to sign '
                      'in again to use MANIS.',
                  confirmLabel: 'Log out',
                  destructive: true,
                );
                if (ok) {
                  await ref.read(authControllerProvider.notifier).signOut();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreToolCard extends StatelessWidget {
  const _MoreToolCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.titleColor,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.all(ManisSpace.s3),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          style: text.titleSmall?.copyWith(color: titleColor),
                        ),
                        const SizedBox(height: 3),
                        Text(subtitle, style: text.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: ManisSpace.s2),
                  ExcludeSemantics(
                    child: Text(
                      '›',
                      style: text.headlineSmall?.copyWith(color: c.action),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
