import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../providers/data_providers.dart';
import 'auth_widgets.dart';

/// Welcome · Before login: choose Log in or Create account.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
                    decoration: BoxDecoration(
                      color: authPanel,
                      borderRadius: BorderRadius.circular(23),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: authPill,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            'SALON OWNER APP',
                            style: text.labelSmall?.copyWith(
                              color: authPillText,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 21),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: MediaQuery(
                            data: MediaQuery.of(context)
                                .copyWith(textScaler: TextScaler.noScaling),
                            child: Text(
                              'MANIS',
                              maxLines: 1,
                              style: text.displayMedium?.copyWith(
                                color: Colors.white,
                                fontSize: 64,
                                height: 67 / 64,
                                letterSpacing: -1.92,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'Manicure Appointment Management and Inventory System',
                          style: text.bodyLarge?.copyWith(
                            color: authPanelText,
                            fontSize: 15,
                            height: 21 / 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 21),
                        const Divider(color: authPanelRule, height: 1),
                        const SizedBox(height: 21),
                        if (largeText)
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Capability('Appointments', 'Manage bookings'),
                              SizedBox(height: 12),
                              _Capability('Inventory', 'Track salon supplies'),
                            ],
                          )
                        else
                          const Row(
                            children: [
                              Expanded(
                                child: _Capability(
                                  'Appointments',
                                  'Manage bookings',
                                ),
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: _Capability(
                                  'Inventory',
                                  'Track salon supplies',
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  AuthCard(
                    children: [
                      Text(
                        'Welcome',
                        style: text.displayMedium?.copyWith(
                          fontSize: 26,
                          height: 34 / 26,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Log in or create an account to manage your salon.',
                        style: text.bodySmall?.copyWith(fontSize: 13),
                      ),
                      if (ref.watch(usingMockDataProvider)) ...[
                        const SizedBox(height: ManisSpace.s3),
                        Material(
                          color: c.warningSoft,
                          borderRadius: BorderRadius.circular(8),
                          child: const Padding(
                            padding: EdgeInsets.all(ManisSpace.s3),
                            child: Text(
                              'Demo data: not connected to Supabase, so '
                              "changes won't be saved. Run with "
                              '--dart-define-from-file=env.json.',
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: () => context.push('/login'),
                        child: const Text('Log in'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => context.push('/signup'),
                        child: const Text('Create account'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const CustomerBookingNote(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Capability extends StatelessWidget {
  const _Capability(this.title, this.subtitle);
  final String title, subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(
        color: authPanelTile,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              maxLines: 1,
              style: text.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: text.bodySmall?.copyWith(color: authPanelText)),
        ],
      ),
    );
  }
}
