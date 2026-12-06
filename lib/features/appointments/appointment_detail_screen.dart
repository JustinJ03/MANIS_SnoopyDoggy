import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/repositories.dart';
import '../../core/models/enums.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/readable.dart';
import '../../core/widgets/status_label.dart';
import '../../theme/manis_theme.dart';
import '../customers/customers_screen.dart';

/// UI-04 Appointment detail: full booking info, cancel, and Mark Completed
/// (BR-12, FR-07, FR-11, FR-12).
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

  Future<void> _run(
    Booking b, {
    required String title,
    required String message,
    required String confirmLabel,
    required bool destructive,
    required Future<String> Function() action,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmAction(
      context,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      destructive: destructive,
    );
    if (!ok) return;
    setState(() => _saving = true);
    try {
      showSnack(messenger, await action());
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

  Future<void> _complete(Booking b) => _run(
    b,
    title: 'Mark completed?',
    message:
        'Records a ${formatRm(b.service.priceRm)} ${b.service.serviceType} '
        'sale and deducts the stock ${b.service.name} uses.',
    confirmLabel: 'Mark completed',
    destructive: false,
    action: () async {
      final sale = await completeBooking(ref, b);
      return 'Completed. ${formatRm(sale.amountRm)} recorded.';
    },
  );

  Future<void> _cancel(Booking b) => _run(
    b,
    title: 'Cancel booking?',
    message: 'This frees the slot for ${b.customer.name}.',
    confirmLabel: 'Cancel booking',
    destructive: true,
    action: () async {
      final a = await ref
          .read(appointmentRepositoryProvider)
          .changeStatus(
            b.appointment.appointmentId,
            AppointmentStatus.cancelled,
          );
      invalidateBookings(ref, a);
      return 'Booking cancelled.';
    },
  );

  @override
  Widget build(BuildContext context) {
    final id = widget.appointmentId;
    final text = Theme.of(context).textTheme;
    final enabled = !_saving && ref.watch(onlineProvider);

    Widget heading(String s) => Padding(
      padding: const EdgeInsets.only(top: ManisSpace.s6, bottom: ManisSpace.s2),
      child: Semantics(header: true, child: Text(s, style: text.titleSmall)),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Appointment')),
      body: AsyncView(
        value: ref.watch(bookingProvider(id)),
        onRetry: () => ref.invalidate(bookingProvider(id)),
        builder: (b) {
          final a = b.appointment;
          final notes = present(b.customer.profile.treatmentNotes);
          return Readable(
            builder: (context, insets) => ListView(
              padding: insets,
              children: [
                Text(formatDate(mytDayOf(a.startAt)), style: text.titleSmall),
                Text(
                  formatTimeRange(a.startAt, a.endAt),
                  style: text.bodyMedium,
                ),
                const SizedBox(height: ManisSpace.s2),
                Wrap(
                  spacing: ManisSpace.s2,
                  runSpacing: ManisSpace.s2,
                  children: [
                    StatusLabel.appointment(a.status),
                    StatusLabel.deposit(a.depositStatus),
                  ],
                ),
                heading('Customer'),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(b.customer.name),
                  subtitle: Text(b.customer.whatsappPhone),
                  trailing: const Icon(CupertinoIcons.chevron_forward),
                  onTap: () => context.go('/customers/${a.customerId}'),
                ),
                Wrap(
                  spacing: ManisSpace.s2,
                  runSpacing: ManisSpace.s2,
                  children: profileLabels(b.customer.profile),
                ),
                if (notes != null) ...[
                  const SizedBox(height: ManisSpace.s2),
                  Text('Remarks: $notes', style: text.bodyMedium),
                ],
                heading('Service'),
                Text(b.service.name, style: text.bodyMedium),
                Text(
                  '${b.service.serviceType} · up to ${b.service.durationMax} min'
                  ' · ${formatRm(b.service.priceRm)}',
                  style: text.bodySmall,
                ),
                const SizedBox(height: ManisSpace.s6),
                if (a.status == AppointmentStatus.confirmed)
                  FilledButton(
                    onPressed: enabled ? () => _complete(b) : null,
                    child: const Text('Mark completed'),
                  ),
                if (a.status.holdsSlot) ...[
                  const SizedBox(height: ManisSpace.s3),
                  OutlinedButton(
                    onPressed: enabled ? () => _cancel(b) : null,
                    child: const Text('Cancel booking'),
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
