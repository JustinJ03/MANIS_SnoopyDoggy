import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/manis_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/enums.dart';
import '../../models/sale.dart';
import '../../providers/data_providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/readable.dart';
import '../../widgets/status_label.dart';
import '../customers/customers_screen.dart';

/// UI-04 Appointment detail & POS completion flow (`279:983`, `4:102`,
/// `275:260`, `275:323`, `277:90`, `275:383`).
class AppointmentDetailScreen extends ConsumerStatefulWidget {
  const AppointmentDetailScreen({super.key, required this.appointmentId});
  final String appointmentId;

  @override
  ConsumerState<AppointmentDetailScreen> createState() =>
      _AppointmentDetailScreenState();
}

class _AppointmentDetailScreenState
    extends ConsumerState<AppointmentDetailScreen> {
  var _saving = false;
  var _paymentOpen = false;
  String? _proofPhotoPath;
  PaymentMethod? _selectedMethod;
  String? _paymentError;
  String? _amountError;
  TextEditingController? _amountController;
  final _tngRefController = TextEditingController();
  Sale? _recordedSale;
  Booking? _recordedBooking;

  @override
  void dispose() {
    _amountController?.dispose();
    _tngRefController.dispose();
    super.dispose();
  }

  TextEditingController _amountFor(Booking b) => _amountController ??=
      TextEditingController(text: b.service.priceRm.toStringAsFixed(2));

  String _displayPaymentLabel(PaymentMethod m) => switch (m) {
    PaymentMethod.touchNGo => 'Touch ’n Go eWallet',
    PaymentMethod.cash => 'Cash',
  };

  Future<void> _pickProofPhoto() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
      );
      if (file != null && mounted) {
        setState(() => _proofPhotoPath = file.path);
      }
    } catch (_) {
      showSnack(
        messenger,
        "Couldn't open your photos. Allow photo access for MANIS in Settings.",
      );
    }
  }

  Future<String?> _uploadProofPhoto(String appointmentId) async {
    final path = _proofPhotoPath;
    if (path == null || ref.read(usingMockDataProvider)) return null;
    final bytes = await File(path).readAsBytes();
    final ext = path.split('.').last.toLowerCase();
    final objectPath =
        'receipts/$appointmentId-${DateTime.now().millisecondsSinceEpoch}.$ext';
    final storage = Supabase.instance.client.storage.from('nails image');
    await storage.uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(
        contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
        upsert: false,
      ),
    );
    return storage.getPublicUrl(objectPath);
  }

  Future<void> _save(Booking b, Future<String?> Function() action) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final message = await action();
      if (message != null) showSnack(messenger, message);
    } on StateError {
      // BR-07 refused: changed elsewhere (bot, another device).
      invalidateBookings(ref, b.appointment);
      showSnack(messenger, 'This booking was already updated. Refreshed.');
    } catch (e) {
      showSnack(
        messenger,
        formatErrorMessage(e, "Couldn't save. Check your connection."),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submitComplete(Booking b) async {
    final rawAmount = (_amountController?.text ?? '')
        .replaceAll(RegExp(r'[^0-9.]'), '')
        .trim();
    final parsedAmount = double.tryParse(rawAmount);
    if (parsedAmount == null || parsedAmount <= 0) {
      setState(
        () => _amountError = 'Enter a valid final amount greater than 0.',
      );
      return;
    }
    final method = _selectedMethod;
    if (method == null) {
      setState(() {
        _amountError = null;
        _paymentOpen = true;
        _paymentError = 'Select a payment method to record the sale.';
      });
      return;
    }
    setState(() {
      _amountError = null;
      _paymentError = null;
    });
    await _save(b, () async {
      final uploadedUrl = await _uploadProofPhoto(b.appointment.appointmentId);
      final sale = await completeBooking(
        ref,
        b,
        method,
        amountRm: parsedAmount,
        imageUrl: uploadedUrl,
      );
      if (mounted) {
        setState(() {
          _recordedSale = sale;
          _recordedBooking = b;
        });
      }
      return null;
    });
  }

  Future<void> _cancel(Booking b) async {
    final ok = await confirmAction(
      context,
      title: 'Cancel appointment?',
      message: 'This frees the slot for ${b.customer.name}.',
      confirmLabel: 'Cancel appointment',
      destructive: true,
    );
    if (!ok) return;
    await _save(b, () async {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .changeStatus(
            b.appointment.appointmentId,
            AppointmentStatus.cancelled,
          );
      invalidateBookings(ref, updated);
      return 'Booking cancelled.';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_recordedSale != null && _recordedBooking != null) {
      return _SaleRecordedView(
        sale: _recordedSale!,
        booking: _recordedBooking!,
        localPhotoPath: _proofPhotoPath,
        tngRefController: _tngRefController,
        displayPaymentLabel: _displayPaymentLabel,
      );
    }

    final id = widget.appointmentId;
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final enabled = !_saving && ref.watch(onlineProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Appointment detail')),
      body: AsyncView(
        value: ref.watch(bookingProvider(id)),
        onRetry: () => ref.invalidate(bookingProvider(id)),
        builder: (b) {
          final a = b.appointment;
          final profile = b.customer.profile;
          final notes = present(profile.treatmentNotes);
          final allergy = present(profile.allergyAlert);
          final shape = present(profile.preferredNailShape);
          final amountCtrl = _amountFor(b);

          Widget metaRow(String label, String value) => Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: ManisSpace.s2,
            runSpacing: 2,
            children: [
              Text(label, style: text.labelMedium?.copyWith(color: c.inkMuted)),
              Text(
                value,
                style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          );

          return Readable(
            builder: (context, insets) => ListView(
              padding: insets,
              children: [
                Text(
                  formatEyebrowDate(mytDayOf(a.startAt)),
                  style: text.labelSmall,
                ),
                const SizedBox(height: ManisSpace.s1),
                Text(b.service.name, style: text.displayMedium),
                const SizedBox(height: ManisSpace.s1),
                Text(
                  '${b.customer.name} · ${formatTimeRange(a.startAt, a.endAt)}',
                  style: text.bodySmall?.copyWith(fontSize: 13),
                ),
                const SizedBox(height: ManisSpace.s3),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(ManisSpace.s3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: ManisSpace.s2,
                          runSpacing: ManisSpace.s2,
                          children: [
                            StatusLabel.appointment(a.status),
                            StatusLabel.deposit(a.depositStatus),
                            if (shape != null) StatusLabel('Shape: $shape'),
                          ],
                        ),
                        const SizedBox(height: ManisSpace.s3),
                        Semantics(
                          button: a.customerId != null,
                          label: 'Customer ${b.customer.name}',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: a.customerId == null
                                ? null
                                : () =>
                                      context.go('/customers/${a.customerId}'),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          b.customer.name,
                                          style: text.titleSmall,
                                        ),
                                        if (b.customer.whatsappPhone.isNotEmpty)
                                          Text(
                                            b.customer.whatsappPhone,
                                            style: text.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (a.customerId != null)
                                    Icon(
                                      CupertinoIcons.chevron_forward,
                                      size: 18,
                                      color: c.inkMuted,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const Divider(height: ManisSpace.s4),
                        metaRow(
                          'Deposit',
                          a.depositStatus == DepositStatus.received
                              ? 'RM 15.00 · Touch ’n Go'
                              : a.depositStatus.label,
                        ),
                        const SizedBox(height: 10),
                        metaRow('Booked through', a.bookingSource),
                        const SizedBox(height: 10),
                        metaRow(
                          'Service details',
                          '${b.service.serviceType} · up to '
                              '${b.service.durationMax} min · '
                              '${formatRm(b.service.priceRm)}',
                        ),
                        if (notes != null) ...[
                          const SizedBox(height: 10),
                          metaRow('Remarks', notes),
                        ],
                      ],
                    ),
                  ),
                ),
                if (allergy != null) ...[
                  const SizedBox(height: ManisSpace.s3),
                  Container(
                    padding: const EdgeInsets.all(ManisSpace.s3),
                    decoration: BoxDecoration(
                      color: c.dangerSoft,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: ManisSpace.s2,
                          runSpacing: 2,
                          children: [
                            Text(
                              'Allergy notes',
                              style: text.labelMedium?.copyWith(
                                color: c.danger,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Allergy: $allergy',
                              style: text.labelMedium?.copyWith(
                                color: c.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$allergy sensitivity recorded. '
                          'Review treatment notes before starting.',
                          style: text.bodySmall?.copyWith(color: c.ink),
                        ),
                      ],
                    ),
                  ),
                ],
                if (a.status == AppointmentStatus.confirmed) ...[
                  const SizedBox(height: ManisSpace.s3),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(ManisSpace.s3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Complete appointment',
                            style: text.headlineSmall?.copyWith(fontSize: 18),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Records one sale, deducts linked supplies, and '
                            'adds the visit to ${b.customer.name}’s history.',
                            style: text.bodySmall?.copyWith(fontSize: 13),
                          ),
                          const SizedBox(height: ManisSpace.s3),
                          Text(
                            'Final amount',
                            style: text.labelMedium?.copyWith(
                              color: c.inkMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextFormField(
                            controller: amountCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              prefixText: 'RM ',
                              hintText: b.service.priceRm.toStringAsFixed(2),
                              errorText: _amountError,
                            ),
                          ),
                          const SizedBox(height: ManisSpace.s3),
                          Text(
                            'Payment method',
                            style: text.labelMedium?.copyWith(
                              color: c.inkMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            decoration: BoxDecoration(
                              color: c.surfaceRaised,
                              borderRadius: BorderRadius.circular(
                                ManisRadius.sm,
                              ),
                              border: Border.all(
                                color: _paymentError != null
                                    ? c.danger
                                    : c.lineStrong,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Semantics(
                                  button: true,
                                  label: 'Payment method',
                                  child: InkWell(
                                    onTap: enabled
                                        ? () => setState(
                                            () => _paymentOpen = !_paymentOpen,
                                          )
                                        : null,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minHeight: 49,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                _selectedMethod == null
                                                    ? 'Select Payment'
                                                    : _displayPaymentLabel(
                                                        _selectedMethod!,
                                                      ),
                                                style: text.labelLarge,
                                              ),
                                            ),
                                            Icon(
                                              _paymentOpen
                                                  ? CupertinoIcons.chevron_up
                                                  : CupertinoIcons.chevron_down,
                                              size: 16,
                                              color: c.action,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (_paymentOpen)
                                  for (final m in PaymentMethod.values) ...[
                                    const Divider(height: 1),
                                    Semantics(
                                      button: true,
                                      selected: _selectedMethod == m,
                                      label: _displayPaymentLabel(m),
                                      child: InkWell(
                                        onTap: () => setState(() {
                                          _selectedMethod = m;
                                          _paymentOpen = false;
                                          _paymentError = null;
                                        }),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            minHeight: 48,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                _displayPaymentLabel(m),
                                                style: text.labelLarge,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                              ],
                            ),
                          ),
                          if (_paymentError != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              _paymentError!,
                              style: text.bodySmall?.copyWith(color: c.danger),
                            ),
                          ],
                          const SizedBox(height: ManisSpace.s3),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: ManisSpace.s2,
                            runSpacing: 2,
                            children: [
                              Text(
                                'Proof of service',
                                style: text.labelMedium?.copyWith(
                                  color: c.inkMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${_proofPhotoPath != null ? 1 : 0} / 1 photo',
                                style: text.labelMedium?.copyWith(
                                  color: c.inkMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (_proofPhotoPath case final photoPath?) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(
                                File(photoPath),
                                height: 160,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: enabled ? _pickProofPhoto : null,
                                  icon: const Icon(
                                    CupertinoIcons.photo_on_rectangle,
                                  ),
                                  label: Text(
                                    _proofPhotoPath == null
                                        ? '+ Add photo'
                                        : 'Change photo',
                                  ),
                                ),
                              ),
                              if (_proofPhotoPath != null) ...[
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: enabled
                                      ? () => setState(
                                          () => _proofPhotoPath = null,
                                        )
                                      : null,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: c.danger,
                                  ),
                                  child: const Text('Remove'),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: ManisSpace.s3),
                          FilledButton(
                            onPressed: enabled
                                ? () => _submitComplete(b)
                                : null,
                            child: Text(
                              _saving
                                  ? 'Saving…'
                                  : 'Mark completed & record sale',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (a.status.holdsSlot) ...[
                  const SizedBox(height: ManisSpace.s3),
                  OutlinedButton(
                    onPressed: enabled ? () => _cancel(b) : null,
                    style: OutlinedButton.styleFrom(foregroundColor: c.action),
                    child: const Text('Cancel appointment'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SaleRecordedView extends StatelessWidget {
  const _SaleRecordedView({
    required this.sale,
    required this.booking,
    required this.localPhotoPath,
    required this.tngRefController,
    required this.displayPaymentLabel,
  });

  final Sale sale;
  final Booking booking;
  final String? localPhotoPath;
  final TextEditingController tngRefController;
  final String Function(PaymentMethod) displayPaymentLabel;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final isCash = sale.paymentMethod == PaymentMethod.cash;
    final hasImage =
        (sale.image != null && sale.image!.isNotEmpty) ||
        localPhotoPath != null;

    Widget ledgerRow(String left, String right, {bool bold = false}) => Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: ManisSpace.s2,
      runSpacing: 2,
      children: [
        Text(
          left,
          style: bold
              ? text.titleSmall
              : text.bodyMedium?.copyWith(color: c.inkMuted),
        ),
        Text(
          right,
          style: bold
              ? text.titleSmall
              : text.labelLarge?.copyWith(color: c.ink),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Sale Recorded')),
      body: Readable(
        builder: (context, insets) => ListView(
          padding: insets,
          children: [
            if (isCash) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ManisSpace.s4),
                  child: Column(
                    children: [
                      const StatusLabel(
                        'Cash Payment Recorded',
                        tone: Tone.success,
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      Text(
                        formatRm(sale.amountRm),
                        style: text.displayMedium?.copyWith(fontSize: 32),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${formatDate(mytDayOf(sale.paidAt))} · '
                        '${formatTime(sale.paidAt)}',
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      _CashTenderedSummary(due: sale.amountRm),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ManisSpace.s3),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'SALE & BOOKING LEDGER',
                      style: text.labelSmall?.copyWith(color: c.inkMuted),
                    ),
                    const SizedBox(height: ManisSpace.s3),
                    ledgerRow('Customer', booking.customer.name),
                    const SizedBox(height: 8),
                    ledgerRow(
                      'Payment Method',
                      sale.paymentMethod == null
                          ? '—'
                          : displayPaymentLabel(sale.paymentMethod!),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: ManisSpace.s3),
                      child: Divider(height: 1),
                    ),
                    ledgerRow(booking.service.name, formatRm(sale.amountRm)),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: ManisSpace.s3),
                      child: Divider(height: 1),
                    ),
                    ledgerRow(
                      isCash ? 'Net Sale Recorded' : 'Total Due',
                      formatRm(sale.amountRm),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ),
            if (!isCash) ...[
              const SizedBox(height: ManisSpace.s3),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Scan Touch ’n Go eWallet QR',
                        style: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(ManisSpace.s3),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.line),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'Salon Merchant Account',
                              style: text.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatRm(sale.amountRm),
                              style: text.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Ask customer to scan QR and show the TNG receipt.',
                              textAlign: TextAlign.center,
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: ManisSpace.s3),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: ManisSpace.s2,
                        runSpacing: 2,
                        children: [
                          Text(
                            'TNG Reference ID',
                            style: text.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Last 6 digits (Optional · UI-only)',
                            style: text.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: tngRefController,
                        decoration: const InputDecoration(
                          hintText: 'Enter last 6 digits',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (hasImage) ...[
              const SizedBox(height: ManisSpace.s3),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ManisSpace.s3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: ManisSpace.s2,
                        runSpacing: 2,
                        children: [
                          Text('Nail-art picture', style: text.titleSmall),
                          Text(
                            '1 photo',
                            style: text.labelMedium?.copyWith(color: c.action),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: sale.image != null && sale.image!.isNotEmpty
                            ? Image.network(
                                sale.image!,
                                height: 180,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              )
                            : Image.file(
                                File(localPhotoPath!),
                                height: 180,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                      ),
                      const SizedBox(height: 6),
                      Text(booking.service.name, style: text.labelMedium),
                      Text(
                        formatDate(mytDayOf(sale.paidAt)),
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: ManisSpace.s4),
            FilledButton(
              onPressed: () => showSnack(
                ScaffoldMessenger.of(context),
                'Receipt preview ready (UI-only — no PDF storage configured).',
              ),
              child: const Text('Download Receipt'),
            ),
            const SizedBox(height: ManisSpace.s3),
            OutlinedButton(
              onPressed: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  context.go('/schedule');
                }
              },
              style: OutlinedButton.styleFrom(foregroundColor: c.action),
              child: const Text('Back to Schedule'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cash summary for the Sale Recorded receipt. The tendered amount defaults to
/// the exact amount due; the owner may type a larger amount to preview change.
/// UI-only: public.sales has no tendered/change columns.
class _CashTenderedSummary extends StatefulWidget {
  const _CashTenderedSummary({required this.due});

  final double due;

  @override
  State<_CashTenderedSummary> createState() => _CashTenderedSummaryState();
}

class _CashTenderedSummaryState extends State<_CashTenderedSummary> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    final typed = double.tryParse(_controller.text.trim());
    final tendered = (typed != null && typed >= widget.due)
        ? typed
        : widget.due;
    final change = tendered - widget.due;

    Widget cell(String label, String value, {Color? valueColor}) => Column(
      children: [
        Text(label, style: text.bodySmall?.copyWith(color: c.ink)),
        const SizedBox(height: 2),
        Text(value, style: text.titleSmall?.copyWith(color: valueColor)),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: ManisSpace.s4,
            vertical: ManisSpace.s3,
          ),
          decoration: BoxDecoration(
            color: c.blushSoft,
            borderRadius: BorderRadius.circular(15),
          ),
          child: largeText
              ? Column(
                  children: [
                    cell('Cash Tendered', formatRm(tendered)),
                    const SizedBox(height: ManisSpace.s2),
                    cell(
                      'Change Returned',
                      formatRm(change),
                      valueColor: c.success,
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: cell('Cash Tendered', formatRm(tendered))),
                    Container(width: 1.5, height: 28, color: c.action),
                    Expanded(
                      child: cell(
                        'Change Returned',
                        formatRm(change),
                        valueColor: c.success,
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: ManisSpace.s2),
        TextField(
          controller: _controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Cash tendered (optional · UI-only)',
            hintText: 'Defaults to the exact amount due',
          ),
        ),
      ],
    );
  }
}
