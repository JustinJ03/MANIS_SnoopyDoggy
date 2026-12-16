import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../widgets/readable.dart';

/// Structured Help guide matching Figma `4:258` and subpages `28:451`,
/// `28:532`, `28:579`, `28:626`, and `28:673`.
class HelpGuideStep {
  const HelpGuideStep(this.title, this.description);
  final String title;
  final String description;
}

class HelpGuideArticle {
  const HelpGuideArticle({
    required this.title,
    required this.summary,
    required this.subtitle,
    required this.steps,
    required this.noteTitle,
    required this.noteBody,
  });

  final String title;
  final String summary;
  final String subtitle;
  final List<HelpGuideStep> steps;
  final String noteTitle;
  final String noteBody;
}

const helpGuides = [
  HelpGuideArticle(
    title: 'Review booking requests',
    summary:
        'Accept or reject new bookings, and confirm cancellation and '
        'reschedule requests.',
    subtitle: 'From a new WhatsApp request to a confirmed appointment.',
    steps: [
      HelpGuideStep(
        'Check the request',
        'Open Requests and check the label on each card: New Booking, '
            'Cancellation or Reschedule.',
      ),
      HelpGuideStep(
        'Accept or reject',
        'Check the customer details and allergy alert, then tap Accept, or '
            'Reject if you can’t take the booking.',
      ),
      HelpGuideStep(
        'Cancellations and reschedules',
        'For a cancellation, tap Confirm Cancellation. For a reschedule, check '
            'the requested time, then tap Confirm Reschedule or Reject.',
      ),
    ],
    noteTitle: 'Where confirmed bookings go',
    noteBody:
        'Accepted bookings and confirmed reschedules show under Confirmed on '
        'the Schedule tab.',
  ),
  HelpGuideArticle(
    title: 'Complete a visit',
    summary:
        'Confirm the final sale amount and payment method. Linked supplies are '
        'deducted automatically.',
    subtitle: 'Finish an appointment and record the sale.',
    steps: [
      HelpGuideStep(
        'Open the appointment',
        'After the service, open Schedule and tap the customer’s confirmed '
            'appointment.',
      ),
      HelpGuideStep(
        'Check the payment details',
        'In Complete appointment, verify the Final amount and select the '
            'Payment method used.',
      ),
      HelpGuideStep(
        'Complete and record the sale',
        'Tap Mark completed & record sale to finish the appointment.',
      ),
    ],
    noteTitle: 'What MANIS updates',
    noteBody:
        'MANIS records the sale, deducts linked supplies from inventory, and '
        'adds the completed visit to the customer’s history.',
  ),
  HelpGuideArticle(
    title: 'Update stock',
    summary:
        'Edit the quantity on hand and set a reorder level to receive '
        'low-stock alerts.',
    subtitle: 'Keep on-hand quantities and low-stock alerts accurate.',
    steps: [
      HelpGuideStep(
        'Find the item',
        'Open Inventory, find the supply you want to update, and tap Edit.',
      ),
      HelpGuideStep(
        'Enter the latest count',
        'Set Quantity on hand to what you have now. Set Reorder level to the '
            'quantity at which you want a low-stock alert.',
      ),
      HelpGuideStep(
        'Save the update',
        'Check the quantity and unit, then tap Save stock update.',
      ),
    ],
    noteTitle: 'How low-stock alerts work',
    noteBody:
        'MANIS flags an item when its quantity is at or below its reorder '
        'level.',
  ),
  HelpGuideArticle(
    title: 'Export monthly sales',
    summary: 'Select a month to export the matching report for Excel.',
    subtitle: 'Save a month’s sales report as a spreadsheet.',
    steps: [
      HelpGuideStep(
        'Choose a month',
        'Open Sales and reports and use the month selector to find the period '
            'you want.',
      ),
      HelpGuideStep(
        'Review the report',
        'Check Total revenue and the breakdown by service type. The report '
            'includes completed appointments for that month.',
      ),
      HelpGuideStep(
        'Export the workbook',
        'Tap Export to Excel (copy CSV), then paste or save the rows in Excel.',
      ),
    ],
    noteTitle: 'The totals stay the same',
    noteBody:
        'The export includes the same rows and totals as the report on screen.',
  ),
  HelpGuideArticle(
    title: 'When the assistant is offline',
    summary:
        'Open Requests or review offline cached data while your connection '
        'recovers.',
    subtitle: 'Handle WhatsApp booking activity and offline sync.',
    steps: [
      HelpGuideStep(
        'Check cached schedules',
        'Lists you already opened stay readable offline so you can check '
            'today’s confirmed appointments.',
      ),
      HelpGuideStep(
        'Queue stock adjustments',
        'Stock quantity edits made offline are saved on your phone and sent '
            'automatically once you reconnect.',
      ),
      HelpGuideStep(
        'Review requests when back online',
        'Pull down on Requests once connected to load new WhatsApp booking, '
            'cancellation and reschedule requests.',
      ),
    ],
    noteTitle: 'Decisions need a connection',
    noteBody:
        'Accept, Reject and Confirm buttons turn off while you’re offline and '
        'turn back on once you reconnect.',
  ),
];

/// UI-10 Help (`4:258`): quick guide directory pushing step-by-step subpages.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Help')),
      body: Readable(
        builder: (context, insets) => ListView(
          padding: insets,
          children: [
            Text('OWNER GUIDE', style: text.labelSmall),
            const SizedBox(height: ManisSpace.s1),
            Text('How can I help?', style: text.displayMedium),
            const SizedBox(height: ManisSpace.s1),
            Text(
              'Quick reference for managing by.cashlyn in MANIS.',
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ManisSpace.s3),
            for (final guide in helpGuides) ...[
              Card(
                clipBehavior: Clip.antiAlias,
                child: Semantics(
                  button: true,
                  child: InkWell(
                    onTap: () =>
                        Navigator.of(context, rootNavigator: true).push<void>(
                          MaterialPageRoute(
                            builder: (_) => HelpArticleScreen(article: guide),
                          ),
                        ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 64),
                      child: Padding(
                        padding: const EdgeInsets.all(ManisSpace.s3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(guide.title, style: text.titleSmall),
                                  const SizedBox(height: 3),
                                  Text(guide.summary, style: text.bodySmall),
                                ],
                              ),
                            ),
                            const SizedBox(width: ManisSpace.s2),
                            ExcludeSemantics(
                              child: Text(
                                '›',
                                style: text.headlineSmall?.copyWith(
                                  color: c.action,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: ManisSpace.s3),
            ],
          ],
        ),
      ),
    );
  }
}

/// UI-10B..F Step-by-step Help article subpage (`28:451`, `28:532`, `28:579`,
/// `28:626`, `28:673`).
class HelpArticleScreen extends StatelessWidget {
  const HelpArticleScreen({super.key, required this.article});
  final HelpGuideArticle article;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Help')),
      body: Readable(
        builder: (_, insets) => ListView(
          padding: insets,
          children: [
            Text('OWNER GUIDE', style: text.labelSmall),
            const SizedBox(height: ManisSpace.s1),
            Text(article.title, style: text.displayMedium),
            const SizedBox(height: ManisSpace.s1),
            Text(
              article.subtitle,
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ManisSpace.s3),
            for (final (i, step) in article.steps.indexed) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ManisSpace.s3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.blush,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: text.labelLarge?.copyWith(
                            color: c.inkOnBlush,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: ManisSpace.s3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              step.title,
                              style: text.titleSmall?.copyWith(fontSize: 16),
                            ),
                            const SizedBox(height: 4),
                            Text(step.description, style: text.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ManisSpace.s2),
            ],
            const SizedBox(height: ManisSpace.s2),
            Container(
              padding: const EdgeInsets.all(ManisSpace.s3),
              decoration: BoxDecoration(
                color: c.blushSoft,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    article.noteTitle,
                    style: text.labelLarge?.copyWith(
                      color: c.action,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(article.noteBody, style: text.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
