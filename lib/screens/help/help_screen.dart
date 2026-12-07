import 'package:material_ui/material_ui.dart';

import '../../widgets/readable.dart';
import '../../core/theme/manis_theme.dart';

/// (topic, steps) for UI-10. Plain text so it reflows at large font sizes.
const helpTopics = [
  (
    'Getting started',
    [
      'Schedule shows today. Use the arrows or the calendar to change day.',
      'Each day holds at most 5 bookings; Pending and Confirmed both use a slot.',
      'Pull down on any list to load the latest bookings from WhatsApp.',
    ],
  ),
  (
    'Confirming a request',
    [
      'Open Requests and check the deposit screenshot.',
      'Tap Confirm once the RM15 deposit has arrived, or Reject to free the slot.',
      'Cancellation requests come first: Approve frees the slot, Keep booking '
          'leaves it confirmed.',
    ],
  ),
  (
    'Finishing an appointment',
    [
      'Tap the booking on the Schedule to open its details.',
      'Tap Mark completed and choose how they paid. MANIS records the sale, '
          'uses up the stock the service needs, and adds the visit to the '
          'customer history.',
      'Use Cancel booking if the customer does not come.',
    ],
  ),
  (
    'Customers',
    [
      'Search by name or phone number.',
      'A red Allergy label means: check the profile before you start.',
    ],
  ),
  (
    'Stock',
    [
      'Use + and - on Inventory as you open or finish a product.',
      'Tap the pencil to change an item\'s name, unit, quantity or reorder level.',
      'Low stock filters the items at or below their reorder level.',
    ],
  ),
  (
    'Sales and Excel export',
    [
      'More > Sales and reports shows each month\'s sales by service type.',
      'Tap Export to Excel to copy the month as CSV, then paste it into Excel.',
    ],
  ),
  (
    'Bot replies and FAQ',
    [
      'More > Bot Logs & FAQ lists what the WhatsApp bot answered.',
      'Mark a wrong reply so it can be fixed, and edit the FAQ answers it uses.',
    ],
  ),
  (
    'No connection',
    [
      'Lists you already opened stay readable offline.',
      'Stock changes made offline are kept and sent when you are back online.',
    ],
  ),
];

/// UI-10 Help: onboarding hints and quick guides (SRS 2.7).
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Help')),
      body: Readable(
        builder: (context, insets) => ListView(
          padding: insets,
          children: [
            for (final (topic, steps) in helpTopics)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(topic, style: text.titleSmall),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                childrenPadding: const EdgeInsets.only(bottom: ManisSpace.s4),
                children: [
                  for (final (i, s) in steps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: ManisSpace.s2),
                      child: Text('${i + 1}. $s', style: text.bodyMedium),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
