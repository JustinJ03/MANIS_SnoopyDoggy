import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/customer.dart';
import '../../models/enums.dart';
import '../../providers/data_providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/readable.dart';
import '../../widgets/status_label.dart';
import 'customers_screen.dart' show present;

/// UI-06B Customer profile (`24:5`), `Edit profile and notes` (`27:5`),
/// `Delete this Customer Profile?` (`273:289`), and `Booking Receipt`
/// (`264:146`, `268:1846`).
class CustomerDetailScreen extends ConsumerStatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<CustomerDetailScreen> createState() =>
      _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen> {
  var _saving = false;

  Future<void> _editCustomer(Customer c) async {
    final edited = await Navigator.of(context, rootNavigator: true)
        .push<Customer>(
          MaterialPageRoute(builder: (_) => CustomerEditScreen(customer: c)),
        );
    if (edited == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final saved = await ref.read(customerRepositoryProvider).save(edited);
      invalidateCustomer(ref, c.customerId);
      showSnack(messenger, 'Saved notes for ${saved.name}.');
    } on ArgumentError catch (e) {
      showSnack(messenger, '${e.message}');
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
    return Scaffold(
      appBar: AppBar(title: const Text('Customer profile')),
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
    final bookings = history.value ?? const <Booking>[];
    final visits = history.value
        ?.where((b) => b.appointment.status == AppointmentStatus.completed)
        .length;
    final allergy = present(c.profile.allergyAlert);
    final shape = present(c.profile.preferredNailShape);
    final notes = present(c.profile.treatmentNotes);
    final online = ref.watch(onlineProvider);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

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
            Text('CUSTOMER PROFILE', style: text.labelSmall),
            const SizedBox(height: ManisSpace.s1),
            Text(c.name, style: text.displayMedium),
            const SizedBox(height: ManisSpace.s1),
            Text(
              'WhatsApp: '
              '${c.whatsappPhone.isEmpty ? 'Not given' : c.whatsappPhone}',
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              'Completed visits: ${visits == null ? '…' : '$visits'}',
              style: text.bodySmall,
            ),
            const SizedBox(height: ManisSpace.s3),
            if (allergy != null)
              Container(
                padding: const EdgeInsets.all(ManisSpace.s3),
                decoration: BoxDecoration(
                  color: colors.dangerSoft,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Allergy alert',
                      style: text.labelLarge?.copyWith(
                        color: colors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: ManisSpace.s1),
                    Text(allergy, style: text.bodyMedium),
                  ],
                ),
              )
            else
              const Align(
                alignment: Alignment.centerLeft,
                child: StatusLabel('No known allergies'),
              ),
            const SizedBox(height: ManisSpace.s3),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(ManisSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Treatment notes',
                      style: text.titleSmall?.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: ManisSpace.s1),
                    Text(
                      'Preferred nail shape: ${shape ?? 'Not set'}',
                      style: text.labelMedium?.copyWith(
                        color: colors.action,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: ManisSpace.s1),
                    Text(
                      notes ?? 'No notes yet.',
                      style: text.bodyMedium?.copyWith(color: colors.inkMuted),
                    ),
                    const SizedBox(height: ManisSpace.s3),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.action,
                        side: BorderSide(color: colors.lineStrong),
                      ),
                      onPressed: online && !_saving
                          ? () => _editCustomer(c)
                          : null,
                      child: Text(
                        _saving ? 'Saving…' : 'Edit profile and notes',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: ManisSpace.s3),
            _UiOnlyNailArtGalleryCard(largeText: largeText),
            const SizedBox(height: ManisSpace.s4),
            Semantics(
              header: true,
              child: Text(
                'Booking history',
                style: text.titleSmall?.copyWith(fontSize: 17),
              ),
            ),
            const SizedBox(height: ManisSpace.s2),
            if (history.hasError && !history.hasValue)
              Text(
                formatErrorMessage(
                  history.error!,
                  "Couldn't load visits. Pull down to try again.",
                ),
                style: text.bodySmall,
              )
            else if (!history.hasValue)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: ManisSpace.s4),
                child: Center(child: CupertinoActivityIndicator()),
              )
            else if (bookings.isEmpty)
              Text('No visits yet.', style: text.bodyMedium)
            else
              for (final b in bookings) ...[
                _BookingHistoryCard(booking: b),
                const SizedBox(height: ManisSpace.s2),
              ],
          ],
        ),
      ),
    );
  }
}

class _UiOnlyNailArtGalleryCard extends StatelessWidget {
  const _UiOnlyNailArtGalleryCard({required this.largeText});
  final bool largeText;

  @override
  Widget build(BuildContext context) {
    final colors = ManisColors.of(context);
    final text = Theme.of(context).textTheme;

    Widget sampleTile(String title, String subtitle, IconData icon) =>
        Container(
          padding: const EdgeInsets.all(ManisSpace.s3),
          decoration: BoxDecoration(
            color: colors.blushSoft,
            borderRadius: BorderRadius.circular(ManisRadius.sm),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: colors.action, size: 22),
              const SizedBox(height: ManisSpace.s2),
              Text(
                title,
                style: text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(subtitle, style: text.bodySmall),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(ManisSpace.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: ManisSpace.s2,
              runSpacing: ManisSpace.s1,
              children: [
                Text(
                  'Nail-art gallery',
                  style: text.titleSmall?.copyWith(fontSize: 16),
                ),
                const StatusLabel('UI-only'),
              ],
            ),
            const SizedBox(height: ManisSpace.s1),
            Text(
              'UI-only preview: customer nail-art photos are not backed by a '
              'Supabase table yet.',
              style: text.bodySmall,
            ),
            const SizedBox(height: ManisSpace.s2),
            if (largeText) ...[
              sampleTile(
                'Gel Extension',
                'Sample reference',
                CupertinoIcons.sparkles,
              ),
              const SizedBox(height: ManisSpace.s2),
              sampleTile(
                'Classic manicure',
                'Sample reference',
                CupertinoIcons.photo,
              ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: sampleTile(
                      'Gel Extension',
                      'Sample reference',
                      CupertinoIcons.sparkles,
                    ),
                  ),
                  const SizedBox(width: ManisSpace.s2),
                  Expanded(
                    child: sampleTile(
                      'Classic manicure',
                      'Sample reference',
                      CupertinoIcons.photo,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _BookingHistoryCard extends StatelessWidget {
  const _BookingHistoryCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final colors = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final startMyt = toMyt(booking.appointment.startAt);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ManisSpace.s3,
          ManisSpace.s3,
          ManisSpace.s3,
          ManisSpace.s1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: ManisSpace.s2,
              runSpacing: ManisSpace.s1,
              children: [
                Text(booking.service.name, style: text.titleSmall),
                StatusLabel.appointment(booking.appointment.status),
              ],
            ),
            const SizedBox(height: ManisSpace.s1),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: ManisSpace.s2,
              runSpacing: ManisSpace.s1,
              children: [
                Text(
                  '${formatDate(startMyt)} · ${formatTime(startMyt)}',
                  style: text.bodySmall,
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(64, 48),
                    foregroundColor: colors.action,
                    padding: const EdgeInsets.symmetric(
                      horizontal: ManisSpace.s2,
                    ),
                  ),
                  onPressed: () =>
                      Navigator.of(context, rootNavigator: true).push<void>(
                        MaterialPageRoute(
                          builder: (_) =>
                              CustomerReceiptScreen(booking: booking),
                        ),
                      ),
                  child: const Text('View receipt ›'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the Figma `273:289` `Delete this Customer Profile?` modal dialog.
Future<bool> showDeleteCustomerDialog(
  BuildContext context, {
  required String customerName,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final c = ManisColors.of(ctx);
      final text = Theme.of(ctx).textTheme;
      final largeText = MediaQuery.textScalerOf(ctx).scale(14) > 18;

      final cancelBtn = OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.action,
          side: BorderSide(color: c.lineStrong),
        ),
        onPressed: () => Navigator.pop(ctx, false),
        child: const Text('Cancel'),
      );
      final confirmBtn = FilledButton(
        onPressed: () => Navigator.pop(ctx, true),
        child: const Text('Confirm'),
      );

      return Dialog(
        backgroundColor: c.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: c.line),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('CUSTOMER PROFILE', style: text.labelSmall),
                const SizedBox(height: ManisSpace.s2),
                Text(
                  'Delete this Customer Profile?',
                  style: text.headlineSmall?.copyWith(fontSize: 21),
                ),
                const SizedBox(height: ManisSpace.s2),
                Text(customerName, style: text.titleSmall),
                const SizedBox(height: ManisSpace.s2),
                Text(
                  'Deleting this customer’s profile will remove the customer’s '
                  'name, phone number, and profile notes.',
                  style: text.bodySmall?.copyWith(fontSize: 13),
                ),
                const SizedBox(height: ManisSpace.s4),
                if (largeText) ...[
                  confirmBtn,
                  const SizedBox(height: ManisSpace.s2),
                  cancelBtn,
                ] else
                  Row(
                    children: [
                      Expanded(child: cancelBtn),
                      const SizedBox(width: ManisSpace.s2),
                      Expanded(child: confirmBtn),
                    ],
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return ok ?? false;
}

/// UI-06C Full-page `Edit profile and notes` screen (`27:5`).
class CustomerEditScreen extends StatefulWidget {
  const CustomerEditScreen({super.key, required this.customer});
  final Customer customer;

  @override
  State<CustomerEditScreen> createState() => _CustomerEditScreenState();
}

class _CustomerEditScreenState extends State<CustomerEditScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.customer.name);
  late final _phone = TextEditingController(
    text: widget.customer.whatsappPhone,
  );
  late final _shape = TextEditingController(
    text: widget.customer.profile.preferredNailShape ?? '',
  );
  late final _allergy = TextEditingController(
    text: widget.customer.profile.allergyAlert ?? '',
  );
  late final _notes = TextEditingController(
    text: widget.customer.profile.treatmentNotes ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _shape.dispose();
    _allergy.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      Customer(
        customerId: widget.customer.customerId,
        name: _name.text.trim(),
        whatsappPhone: _phone.text.trim(),
        profile: CustomerProfile(
          preferredNailShape: present(_shape.text),
          allergyAlert: present(_allergy.text),
          treatmentNotes: present(_notes.text),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;

    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        s,
        style: text.labelMedium?.copyWith(
          color: c.inkMuted,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile and notes')),
      body: Readable(
        builder: (_, insets) => Form(
          key: _form,
          child: ListView(
            padding: insets,
            children: [
              Text('CUSTOMER PROFILE', style: text.labelSmall),
              const SizedBox(height: ManisSpace.s1),
              Text(widget.customer.name, style: text.displayMedium),
              const SizedBox(height: ManisSpace.s3),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ManisSpace.s3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      label('Full name'),
                      TextFormField(
                        key: const ValueKey('customer_name_field'),
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          hintText: 'Customer full name',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                        validator: (v) => (v?.trim().isEmpty ?? true)
                            ? 'Enter a customer name.'
                            : null,
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      label('WhatsApp number'),
                      TextFormField(
                        key: const ValueKey('customer_phone_field'),
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          hintText: '+60 1X-XXX XXXX',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                        validator: (v) =>
                            RegExp(r'\d').allMatches(v ?? '').length < 7
                            ? 'Enter a valid WhatsApp number.'
                            : null,
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      label('Preferred nail shape'),
                      TextFormField(
                        key: const ValueKey('customer_shape_field'),
                        controller: _shape,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          hintText: 'e.g. Almond, Square',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      label('Allergies'),
                      TextFormField(
                        key: const ValueKey('customer_allergy_field'),
                        controller: _allergy,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        minLines: 2,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: 'Leave blank if none',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      label('Treatment notes'),
                      TextFormField(
                        key: const ValueKey('customer_notes_field'),
                        controller: _notes,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 2,
                        maxLines: 5,
                        decoration: InputDecoration(
                          hintText: 'Product preferences or notes',
                          hintStyle: text.bodyMedium?.copyWith(
                            color: c.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ManisSpace.s3),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ManisSpace.s3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: ManisSpace.s2,
                        runSpacing: ManisSpace.s1,
                        children: [
                          Text(
                            'Nail-art photos',
                            style: text.titleSmall?.copyWith(fontSize: 16),
                          ),
                          const StatusLabel('UI-only'),
                        ],
                      ),
                      const SizedBox(height: ManisSpace.s1),
                      Text(
                        'UI-only preview: photos from customer’s previous '
                        'appointments are not persisted in Supabase.',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ManisSpace.s3),
              FilledButton(onPressed: _save, child: const Text('Save changes')),
              const SizedBox(height: ManisSpace.s2),
              OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// UI-06D `Booking Receipt` screen (`264:146`, `268:1846`).
class CustomerReceiptScreen extends ConsumerWidget {
  const CustomerReceiptScreen({super.key, required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final startMyt = toMyt(booking.appointment.startAt);
    final monthSales = ref.watch(
      monthSalesProvider(mytMonthOf(booking.appointment.startAt)),
    );
    final matchedSale = monthSales.value
        ?.where((s) => s.appointmentId == booking.appointment.appointmentId)
        .firstOrNull;
    final depositReceived =
        booking.appointment.depositStatus == DepositStatus.received;
    final totalPaid =
        matchedSale?.amountRm ??
        (booking.appointment.status == AppointmentStatus.completed
            ? booking.service.priceRm
            : (depositReceived ? 15.0 : 0.0));
    final paymentText = matchedSale?.paymentMethod != null
        ? 'Paid via ${matchedSale!.paymentMethod!.label}'
        : 'Booking status: ${booking.appointment.status.label}';

    Widget detailRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ManisSpace.s2,
        runSpacing: 2,
        children: [
          Text(label, style: text.bodySmall?.copyWith(fontSize: 13)),
          Text(
            value,
            style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Booking Receipt')),
      body: Readable(
        builder: (_, insets) => ListView(
          padding: insets,
          children: [
            Text(
              'Receipt #${booking.appointment.appointmentId.toUpperCase()}',
              textAlign: TextAlign.center,
              style: text.titleSmall?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: ManisSpace.s1),
            Text(
              '${booking.appointment.status.label} · '
              '${formatDate(startMyt)}, ${formatTime(startMyt)}',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ManisSpace.s3),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(ManisSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'BOOKING DETAILS',
                      style: text.labelSmall?.copyWith(color: c.inkMuted),
                    ),
                    const SizedBox(height: ManisSpace.s2),
                    detailRow('Customer', booking.customer.name),
                    detailRow('Service', booking.service.name),
                    detailRow(
                      'Date & Time',
                      '${formatDate(startMyt)} | ${formatTime(startMyt)}',
                    ),
                    detailRow(
                      'Duration',
                      '${booking.service.durationMax} mins',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: ManisSpace.s3),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(ManisSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'PAYMENT SUMMARY',
                      style: text.labelSmall?.copyWith(color: c.inkMuted),
                    ),
                    const SizedBox(height: ManisSpace.s2),
                    detailRow(
                      booking.service.name,
                      formatRm(booking.service.priceRm),
                    ),
                    detailRow(
                      'Deposit',
                      depositReceived ? 'RM 15.00' : 'RM 0.00',
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: ManisSpace.s2),
                      child: Divider(height: 1),
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: ManisSpace.s2,
                      children: [
                        Text(
                          'Total Paid',
                          style: text.titleSmall?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          formatRm(totalPaid),
                          style: text.titleSmall?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: ManisSpace.s2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: ManisSpace.s3,
                        vertical: ManisSpace.s2,
                      ),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(ManisRadius.sm),
                        border: Border.all(color: c.line),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: ManisSpace.s2,
                        runSpacing: 2,
                        children: [
                          Text(paymentText, style: text.bodySmall),
                          if (matchedSale != null)
                            Text(
                              'Ref: ${matchedSale.saleId.toUpperCase()}',
                              style: text.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (monthSales.isLoading && !monthSales.hasValue) ...[
                      const SizedBox(height: ManisSpace.s2),
                      const Center(child: CircularProgressIndicator()),
                    ] else if (monthSales.hasError && !monthSales.hasValue) ...[
                      const SizedBox(height: ManisSpace.s2),
                      Text(
                        'Recorded sale unavailable offline — showing catalog estimate.',
                        style: text.bodySmall?.copyWith(color: c.inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: ManisSpace.s3),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(ManisSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: ManisSpace.s2,
                      runSpacing: ManisSpace.s1,
                      children: [
                        Text(
                          'Nail-art picture',
                          style: text.titleSmall?.copyWith(fontSize: 16),
                        ),
                        const StatusLabel('UI-only'),
                      ],
                    ),
                    const SizedBox(height: ManisSpace.s1),
                    Text(
                      'UI-only preview: finished nail-art photos are not stored '
                      'in Supabase.',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: ManisSpace.s4),
            FilledButton(
              onPressed: () => showSnack(
                ScaffoldMessenger.of(context),
                'UI-only preview: PDF receipt export is not connected to a '
                'backend service.',
              ),
              child: const Text('Download Receipt PDF'),
            ),
          ],
        ),
      ),
    );
  }
}
