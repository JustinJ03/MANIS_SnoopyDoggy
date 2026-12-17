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
  // Product fields and the photo stay on-device: no backend columns yet.
  final _brandController = TextEditingController();
  final _colourController = TextEditingController();
  final _addOnController = TextEditingController();
  Sale? _recordedSale;
  Booking? _recordedBooking;

  @override
  void dispose() {
    _amountController?.dispose();
    _brandController.dispose();
    _colourController.dispose();
    _addOnController.dispose();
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
          final allergy = present(b.customer.profile.allergyAlert);
          final amountCtrl = _amountFor(b);

          Widget fieldLabel(String label) => Padding(
            padding: const EdgeInsets.only(top: ManisSpace.s3, bottom: 4),
            child: Text(
              label,
              style: text.labelMedium?.copyWith(
                color: c.inkMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusLabel.appointment(a.status),
                        const SizedBox(height: ManisSpace.s3),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: ManisSpace.s2,
                          runSpacing: 2,
                          children: [
                            Text(
                              'Booked through',
                              style: text.labelMedium?.copyWith(
                                color: c.inkMuted,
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
                        Text(
                          'Allergy notes',
                          style: text.labelMedium?.copyWith(
                            color: c.danger,
                            fontWeight: FontWeight.w700,
                          ),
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
                          fieldLabel('Final amount'),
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
                          fieldLabel('Gel polish used (brand)'),
                          TextFormField(
                            key: const ValueKey('pos_gel_brand_field'),
                            controller: _brandController,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              hintText: 'e.g. Sephora',
                            ),
                          ),
                          fieldLabel('Colour code'),
                          TextFormField(
                            key: const ValueKey('pos_colour_code_field'),
                            controller: _colourController,
                            decoration: const InputDecoration(
                              hintText: 'e.g. #FFFFFF',
                            ),
                          ),
                          fieldLabel('Add-on (optional)'),
                          TextFormField(
                            key: const ValueKey('pos_add_on_field'),
                            controller: _addOnController,
                            decoration: const InputDecoration(
                              hintText: 'e.g. Glitter, Cuticle cut',
                            ),
                          ),
                          fieldLabel('Payment method'),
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

/// On-device nail result photo; shows a placeholder if the file is unreadable.
class _NailPhoto extends StatelessWidget {
  const _NailPhoto({required this.path, required this.height});
  final String path;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: LayoutBuilder(
        builder: (context, box) => Image.file(
          File(path),
          width: double.infinity,
          height: height,
          fit: BoxFit.cover,
          cacheWidth: (box.maxWidth * MediaQuery.devicePixelRatioOf(context))
              .round(),
          semanticLabel: 'Nail result photo',
          errorBuilder: (_, _, _) => Container(
            height: height,
            color: c.blushSoft,
            alignment: Alignment.center,
            child: Icon(CupertinoIcons.photo, color: c.action, size: 28),
          ),
        ),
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

    Widget sectionCard(String title, List<Widget> rows) => Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: text.labelSmall?.copyWith(color: c.inkMuted)),
            const SizedBox(height: ManisSpace.s2),
            ...rows,
          ],
        ),
      ),
    );

    const divider = Padding(
      padding: EdgeInsets.symmetric(vertical: ManisSpace.s3),
      child: Divider(height: 1),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Sale Recorded')),
      body: Readable(
        builder: (context, insets) => ListView(
          padding: insets,
          children: [
            sectionCard('SALE & BOOKING LEDGER', [
              ledgerRow('Customer', booking.customer.name),
              const SizedBox(height: 8),
              ledgerRow(
                'Payment Method',
                sale.paymentMethod == null
                    ? '—'
                    : displayPaymentLabel(sale.paymentMethod!),
              ),
              divider,
              ledgerRow(
                booking.service.name,
                formatRm(booking.service.priceRm),
              ),
              if (addOns != null) ...[
                const SizedBox(height: 8),
                ledgerRow('Add-ons', addOns!),
              ],
              divider,
              ledgerRow(
                isCash ? 'Total' : 'Total Due',
                formatRm(sale.amountRm),
                bold: true,
              ),
            ]),
            if (products.isNotEmpty) ...[
              const SizedBox(height: ManisSpace.s3),
              sectionCard('PRODUCT USED', [
                for (final (label, value) in products) ...[
                  ledgerRow(label, value),
                  const SizedBox(height: 4),
                ],
              ]),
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
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: ManisSpace.s4),
            FilledButton(
              onPressed: () => showSnack(
                ScaffoldMessenger.of(context),
                "Receipt download isn't available yet.",
              ),
              child: const Text('Download Receipt'),
            ),
            const SizedBox(height: ManisSpace.s3),
            OutlinedButton(
              onPressed: () => showSnack(
                ScaffoldMessenger.of(context),
                "Receipt sharing isn't available yet.",
              ),
              style: OutlinedButton.styleFrom(foregroundColor: c.action),
              child: const Text('Share Receipt'),
            ),
          ],
        ),
      ),
    );
  }
}
