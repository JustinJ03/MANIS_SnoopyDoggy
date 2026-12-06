import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/repositories.dart';
import '../../core/data/supabase_repositories.dart';
import '../../core/models/enums.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/large_title_page.dart';
import '../../core/widgets/readable.dart';
import '../../core/widgets/status_label.dart';
import '../../theme/manis_theme.dart';

/// UI-03 Appointment requests (FR-10, BR-05–BR-07).
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appointmentsRealtimeProvider);
    return LargeTitlePage(
      title: 'Requests',
      body: AsyncView(
        value: ref.watch(pendingBookingsProvider),
        onRetry: () => ref.invalidate(pendingBookingsProvider),
        builder: (pending) {
          // New requests arrive from the WhatsApp bot, so pull-to-refresh
          // works on the empty list too.
          return Readable(
            builder: (_, insets) => PullToRefresh(
              onRefresh: () => ref.refresh(pendingBookingsProvider.future),
              child: pending.isEmpty
                  ? ListView(
                      padding: insets,
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        EmptyState(
                          'No new requests',
                          hint: 'Pull down to check for new requests.',
                        ),
                      ],
                    )
                  : ListView(
                      padding: insets,
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: _sections(context, pending),
                    ),
            ),
          );
        },
      ),
    );
  }
}

/// Cancellation requests first: they free (or keep) a slot that is already
/// booked, so they are the more time-sensitive decision.
List<Widget> _sections(BuildContext context, List<Booking> requests) {
  final cancellations = [
    for (final b in requests)
      if (b.appointment.status == AppointmentStatus.cancellationRequested) b,
  ];
  final bookings = [
    for (final b in requests)
      if (b.appointment.status != AppointmentStatus.cancellationRequested) b,
  ];
  final style = Theme.of(context).textTheme.titleMedium;
  Iterable<Widget> section(String title, List<Booking> items) sync* {
    if (items.isEmpty) return;
    yield Padding(
      padding: const EdgeInsets.only(top: ManisSpace.s2, bottom: ManisSpace.s2),
      child: Semantics(header: true, child: Text(title, style: style)),
    );
    for (final b in items) {
      yield Padding(
        padding: const EdgeInsets.only(bottom: ManisSpace.s3),
        child: _RequestCard(b, key: ValueKey(b.appointment.appointmentId)),
      );
    }
  }

  return [
    ...section('Cancellation requests', cancellations),
    ...section('Booking requests', bookings),
  ];
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard(this.booking, {super.key});
  final Booking booking;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  var _saving = false;

  bool get _isCancellation =>
      widget.booking.appointment.status ==
      AppointmentStatus.cancellationRequested;

  Future<void> _decide({required bool accept}) async {
    final b = widget.booking;
    final a = b.appointment;
    final slot =
        '${formatDate(toMyt(a.startAt))}, ${formatTimeRange(a.startAt, a.endAt)}';
    final name = b.customer.name;
    // accept: confirm a booking request, or approve a cancellation request.
    final (title, message, label, next, done) = _isCancellation
        ? accept
              ? (
                  'Approve cancellation?',
                  "Cancel $name's booking for $slot. The slot will be freed.",
                  'Approve',
                  AppointmentStatus.cancelled,
                  "Cancelled $name's booking. Slot freed.",
                )
              : (
                  'Keep booking?',
                  "Decline $name's cancellation. The booking for $slot stays confirmed.",
                  'Keep',
                  AppointmentStatus.confirmed,
                  "Kept $name's booking. Still confirmed.",
                )
        : accept
        ? (
            'Confirm deposit?',
            'Mark the RM15 deposit from $name as received and book $slot.',
            'Confirm',
            AppointmentStatus.confirmed,
            'Confirmed $name. Deposit received.',
          )
        : (
            'Reject request?',
            "Cancel $name's request for $slot. The slot will be freed.",
            'Reject',
            AppointmentStatus.cancelled,
            "Rejected $name's request. Slot freed.",
          );
    final ok = await confirmAction(
      context,
      title: title,
      message: message,
      confirmLabel: label,
      // Freeing the slot is the destructive choice either way.
      destructive: next == AppointmentStatus.cancelled,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(appointmentRepositoryProvider)
          .changeStatus(a.appointmentId, next);
      invalidateBookings(ref, a);
      showSnack(messenger, done);
    } on StateError {
      // BR-07 refused: the request was already confirmed, cancelled or
      // removed elsewhere (bot, another device). Retrying can't help.
      invalidateBookings(ref, a);
      showSnack(
        messenger,
        "${b.customer.name}'s request was already updated. The list is refreshed.",
      );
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
    final b = widget.booking;
    final a = b.appointment;
    final text = Theme.of(context).textTheme;
    final enabled = !_saving && ref.watch(onlineProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(ManisSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(b.customer.name, style: text.titleSmall),
            Text(b.service.name, style: text.bodyMedium),
            const SizedBox(height: ManisSpace.s2),
            Text(formatDate(toMyt(a.startAt)), style: text.bodyMedium),
            Text(formatTimeRange(a.startAt, a.endAt), style: text.bodyMedium),
            const SizedBox(height: ManisSpace.s2),
            if (_isCancellation)
              StatusLabel.appointment(a.status)
            else
              StatusLabel.deposit(a.depositStatus),
            const SizedBox(height: ManisSpace.s3),
            Wrap(
              spacing: ManisSpace.s2,
              runSpacing: ManisSpace.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  onPressed: enabled ? () => _decide(accept: true) : null,
                  child: Text(
                    _isCancellation
                        ? 'Approve cancellation'
                        : 'Confirm RM15 deposit',
                  ),
                ),
                OutlinedButton(
                  onPressed: enabled ? () => _decide(accept: false) : null,
                  child: Text(_isCancellation ? 'Keep booking' : 'Reject'),
                ),
                // Greyed buttons alone don't say why; show the save in flight.
                if (_saving)
                  Semantics(
                    label: 'Saving',
                    child: const CupertinoActivityIndicator(),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
