import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/repositories.dart';
import '../../core/models/customer.dart';
import '../../core/models/enums.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/readable.dart';
import '../../core/widgets/sheet_bar.dart';
import '../../core/widgets/status_label.dart';
import '../../theme/manis_theme.dart';
import 'customers_screen.dart' show present;

/// UI-06 Customer profile: contact, `customer_profiles` details and visits.
class CustomerDetailScreen extends ConsumerStatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<CustomerDetailScreen> createState() =>
      _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen> {
  var _saving = false;

  Future<void> _editNotes(Customer c) async {
    final edited = await showModalBottomSheet<CustomerProfile>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (_) => _EditProfileSheet(c.profile),
    );
    if (edited == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(customerRepositoryProvider)
          .saveProfile(c.customerId, edited);
      invalidateCustomer(ref, c.customerId);
      showSnack(messenger, 'Saved notes for ${c.name}.');
    } catch (e) {
      showSnack(
        messenger,
        formatErrorMessage(
          e,
          "Couldn't save. Check your connection and try again.",
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(customerProvider(widget.customerId));
    final name = value.value?.name;
    return Scaffold(
      appBar: AppBar(title: Text(name ?? 'Customer')),
      body: AsyncView(
        value: value,
        onRetry: () => ref.invalidate(customerProvider(widget.customerId)),
        builder: (c) => c == null
            ? const Center(child: EmptyState('Customer not found'))
            : _body(context, c),
      ),
    );
  }

  Widget _body(BuildContext context, Customer c) {
    final text = Theme.of(context).textTheme;
    final colors = ManisColors.of(context);
    final history = ref.watch(customerHistoryProvider(c.customerId));
    final visits = history.value
        ?.where((b) => b.appointment.status == AppointmentStatus.completed)
        .length;
    final allergy = present(c.profile.allergyAlert);
    final shape = present(c.profile.preferredNailShape);
    final notes = present(c.profile.treatmentNotes);
    final now = DateTime.now().toUtc();
    final bookings = history.value ?? const <Booking>[];
    final upcoming = [
      for (final b in bookings.reversed)
        if (!b.appointment.startAt.isBefore(now)) b,
    ];
    final past = [
      for (final b in bookings)
        if (b.appointment.startAt.isBefore(now)) b,
    ];
    final online = ref.watch(onlineProvider);

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: ManisSpace.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: text.bodyMedium)),
          const SizedBox(width: ManisSpace.s3),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: text.titleSmall,
            ),
          ),
        ],
      ),
    );

    Widget heading(String title) => Padding(
      padding: const EdgeInsets.only(top: ManisSpace.s6, bottom: ManisSpace.s2),
      child: Semantics(
        header: true,
        child: Text(title, style: text.titleMedium),
      ),
    );

    Widget visit(Booking b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: ManisSpace.s2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.service.name, style: text.bodyMedium),
                Text(
                  formatDate(toMyt(b.appointment.startAt)),
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
          StatusLabel.appointment(b.appointment.status),
        ],
      ),
    );

    return Readable(
      builder: (context, insets) => PullToRefresh(
        onRefresh: () async {
          ref.invalidate(customerHistoryProvider(c.customerId));
          return ref.refresh(customerProvider(c.customerId).future);
        },
        child: ListView(
          padding: insets,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            row(
              'WhatsApp',
              c.whatsappPhone.isEmpty ? 'Not given' : c.whatsappPhone,
            ),
            row('Visits', visits == null ? '…' : '$visits'),
            const SizedBox(height: ManisSpace.s3),
            if (allergy != null)
              Container(
                padding: const EdgeInsets.all(ManisSpace.s4),
                decoration: BoxDecoration(
                  color: colors.dangerSoft,
                  borderRadius: BorderRadius.circular(ManisRadius.md),
                  border: Border.all(color: colors.danger),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          CupertinoIcons.exclamationmark_triangle,
                          color: colors.danger,
                          size: MediaQuery.textScalerOf(context).scale(18),
                        ),
                        const SizedBox(width: ManisSpace.s2),
                        Expanded(
                          child: Text(
                            'Allergy alert',
                            style: text.titleSmall?.copyWith(
                              color: colors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: ManisSpace.s1),
                    Text(allergy, style: text.bodyMedium),
                  ],
                ),
              )
            else
              const StatusLabel('No known allergies'),
            const SizedBox(height: ManisSpace.s3),
            row('Preferred nail shape', shape ?? 'Not set'),
            const Divider(),
            heading('Treatment notes'),
            Text(notes ?? 'No notes yet.', style: text.bodyMedium),
            const SizedBox(height: ManisSpace.s4),
            OutlinedButton(
              onPressed: online && !_saving ? () => _editNotes(c) : null,
              child: Text(_saving ? 'Saving…' : 'Edit notes'),
            ),
            if (history.hasError && !history.hasValue) ...[
              heading('Past treatments'),
              Text(
                formatErrorMessage(
                  history.error!,
                  "Couldn't load visits. Pull down to try again.",
                ),
                style: text.bodySmall,
              ),
            ] else if (!history.hasValue) ...[
              heading('Past treatments'),
              const Center(child: CupertinoActivityIndicator()),
            ] else ...[
              if (upcoming.isNotEmpty) ...[
                heading('Upcoming'),
                for (final b in upcoming) visit(b),
              ],
              heading('Past treatments'),
              if (past.isEmpty)
                Text('No visits yet.', style: text.bodyMedium)
              else
                for (final b in past) visit(b),
            ],
          ],
        ),
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet(this.profile);
  final CustomerProfile profile;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final _shape = TextEditingController(
    text: widget.profile.preferredNailShape ?? '',
  );
  late final _allergy = TextEditingController(
    text: widget.profile.allergyAlert ?? '',
  );
  late final _notes = TextEditingController(
    text: widget.profile.treatmentNotes ?? '',
  );

  @override
  void dispose() {
    _shape.dispose();
    _allergy.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(
    context,
    CustomerProfile(
      preferredNailShape: present(_shape.text),
      allergyAlert: present(_allergy.text),
      treatmentNotes: present(_notes.text),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetBar(title: 'Edit notes', doneLabel: 'Save', onDone: _done),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                ManisSpace.s4,
                0,
                ManisSpace.s4,
                ManisSpace.s4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _shape,
                    decoration: const InputDecoration(
                      labelText: 'Preferred nail shape (e.g. Almond)',
                    ),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: ManisSpace.s4),
                  TextField(
                    controller: _allergy,
                    decoration: const InputDecoration(
                      labelText: 'Allergy alert (leave blank if none)',
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: ManisSpace.s4),
                  TextField(
                    controller: _notes,
                    decoration: const InputDecoration(
                      labelText: 'Treatment notes',
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 3,
                    maxLines: 6,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
