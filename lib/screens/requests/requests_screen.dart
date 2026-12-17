import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/enums.dart';
import '../../providers/data_providers.dart';
import '../../repositories/supabase_repositories.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/readable.dart';
import '../../widgets/status_label.dart';
import '../schedule/slot_management.dart';

enum _NoticeKind { confirmed, rejected }

class _RequestNotice {
  const _RequestNotice({
    required this.kind,
    required this.title,
    required this.subtitle,
  });

  final _NoticeKind kind;
  final String title;
  final String subtitle;
}

String? _present(String? s) =>
    (s == null || s.trim().isEmpty) ? null : s.trim();

/// UI-03 Appointment requests (FR-10, BR-05–BR-07), redesigned to match Figma
/// frames `155:9`, `269:2344`, `155:205`, `269:2453`, `269:2581`
/// (excluding `273:429` double-confirm-booking per handoff).
class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  _RequestNotice? _notice;

  void _setNotice(_RequestNotice notice) {
    if (mounted) setState(() => _notice = notice);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appointmentsRealtimeProvider);
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Appointment requests')),
      body: AsyncView(
        value: ref.watch(pendingBookingsProvider),
        onRetry: () => ref.invalidate(pendingBookingsProvider),
        builder: (pending) {
          final countLabel =
              '${pending.length} '
              '${pending.length == 1 ? 'booking' : 'bookings'} pending';

          return Readable(
            builder: (_, insets) => PullToRefresh(
              onRefresh: () => ref.refresh(pendingBookingsProvider.future),
              child: ListView(
                padding: insets,
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Text('BOOKING INBOX', style: text.labelSmall),
                  const SizedBox(height: ManisSpace.s1),
                  Text(countLabel, style: text.displayMedium),
                  const SizedBox(height: ManisSpace.s1),
                  Text(
                    'Review requests and verify deposits manually.',
                    style: text.bodySmall?.copyWith(fontSize: 13),
                  ),
                  if (_notice case final n?
                      when n.kind == _NoticeKind.confirmed) ...[
                    const SizedBox(height: ManisSpace.s3),
                    _ConfirmedNoticeBanner(notice: n),
                  ],
                  const SizedBox(height: ManisSpace.s3),
                  if (pending.isEmpty)
                    const EmptyState(
                      'No new requests',
                      hint: 'Pull down to check for new requests.',
                    )
                  else
                    ..._sections(context, pending, _setNotice),
                  const SizedBox(height: ManisSpace.s2),
                  Semantics(
                    button: true,
                    label: 'Create manual booking',
                    child: Material(
                      color: c.blush,
                      borderRadius: BorderRadius.circular(15),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ManualBookingScreen(initialDay: todayMyt()),
                          ),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Center(
                            child: Text(
                              '+ Create manual booking',
                              style: text.labelLarge?.copyWith(
                                color: c.inkOnBlush,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_notice case final n?
                      when n.kind == _NoticeKind.rejected) ...[
                    const SizedBox(height: ManisSpace.s3),
                    _RejectedNoticeBanner(notice: n),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ConfirmedNoticeBanner extends StatelessWidget {
  const _ConfirmedNoticeBanner({required this.notice});
  final _RequestNotice notice;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.successSoft,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            notice.title,
            style: text.labelMedium?.copyWith(
              color: c.success,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            notice.subtitle,
            style: text.bodySmall?.copyWith(color: c.success),
          ),
        ],
      ),
    );
  }
}

class _RejectedNoticeBanner extends StatelessWidget {
  const _RejectedNoticeBanner({required this.notice});
  final _RequestNotice notice;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF44263A),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            notice.title,
            style: text.labelLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            notice.subtitle,
            style: text.bodySmall?.copyWith(color: const Color(0xFFF8E5EE)),
          ),
        ],
      ),
    );
  }
}

/// Cancellation requests first: they free (or keep) a slot that is already
/// booked, so they are the more time-sensitive decision.
List<Widget> _sections(
  BuildContext context,
  List<Booking> requests,
  ValueChanged<_RequestNotice> onNotice,
) {
  final cancellations = [
    for (final b in requests)
      if (b.appointment.status == AppointmentStatus.cancellationRequested) b,
  ];
  final bookings = [
    for (final b in requests)
      if (b.appointment.status != AppointmentStatus.cancellationRequested) b,
  ];
  final style = Theme.of(context).textTheme.titleSmall?.copyWith(fontSize: 17);

  Iterable<Widget> section(String title, List<Booking> items) sync* {
    if (items.isEmpty) return;
    yield Padding(
      padding: const EdgeInsets.only(top: ManisSpace.s1, bottom: ManisSpace.s2),
      child: Semantics(header: true, child: Text(title, style: style)),
    );
    for (final b in items) {
      yield Padding(
        padding: const EdgeInsets.only(bottom: ManisSpace.s3),
        child: _RequestCard(
          b,
          key: ValueKey(b.appointment.appointmentId),
          onNotice: onNotice,
        ),
      );
    }
  }

  return [
    ...section('Cancellation requests', cancellations),
    ...section('Booking requests', bookings),
  ];
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard(this.booking, {super.key, required this.onNotice});
  final Booking booking;
  final ValueChanged<_RequestNotice> onNotice;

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
    final dateStr = formatDate(toMyt(a.startAt));
    final timeStr = formatTimeRange(a.startAt, a.endAt);
    final slot = '$dateStr, $timeStr';
    final name = b.customer.name;
    final (title, message, label, next, done, notice) = _isCancellation
        ? accept
              ? (
                  'Approve cancellation?',
                  "Cancel $name's booking for $slot. The slot will be freed.",
                  'Approve',
                  AppointmentStatus.cancelled,
                  "Cancelled $name's booking. Slot freed.",
                  _RequestNotice(
                    kind: _NoticeKind.rejected,
                    title: 'Cancellation approved',
                    subtitle: '$name’s booking was cancelled.',
                  ),
                )
              : (
                  'Keep booking?',
                  "Decline $name's cancellation. The booking for $slot stays confirmed.",
                  'Keep',
                  AppointmentStatus.confirmed,
                  "Kept $name's booking. Still confirmed.",
                  _RequestNotice(
                    kind: _NoticeKind.confirmed,
                    title: '$name’s booking is confirmed',
                    subtitle: '${b.service.name} · $dateStr · $timeStr',
                  ),
                )
        : accept
        ? (
            'Confirm deposit?',
            'Mark the RM15 deposit from $name as received and book $slot.',
            'Confirm',
            AppointmentStatus.confirmed,
            'Confirmed $name. Deposit received.',
            _RequestNotice(
              kind: _NoticeKind.confirmed,
              title: '$name’s booking is confirmed',
              subtitle: '${b.service.name} · $dateStr · $timeStr',
            ),
          )
        : (
            'Reject request?',
            "Cancel $name's request for $slot. The slot will be freed.",
            'Reject',
            AppointmentStatus.cancelled,
            "Rejected $name's request. Slot freed.",
            _RequestNotice(
              kind: _NoticeKind.rejected,
              title: 'Request rejected',
              subtitle: '$name’s request was cancelled.',
            ),
          );

    final ok = await confirmAction(
      context,
      title: title,
      message: message,
      confirmLabel: label,
      destructive: next == AppointmentStatus.cancelled,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(appointmentRepositoryProvider)
          .changeStatus(a.appointmentId, next);
      widget.onNotice(notice);
      invalidateBookings(ref, a);
      showSnack(messenger, done);
    } on StateError {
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
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final enabled = !_saving && ref.watch(onlineProvider);
    final allergy = _present(b.customer.profile.allergyAlert);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    final rejectButton = OutlinedButton(
      onPressed: enabled ? () => _decide(accept: false) : null,
      style: OutlinedButton.styleFrom(foregroundColor: c.action),
      child: Text(_isCancellation ? 'Keep booking' : 'Reject'),
    );
    final acceptButton = FilledButton(
      onPressed: enabled ? () => _decide(accept: true) : null,
      child: Text(
        _isCancellation ? 'Approve cancellation' : 'Confirm RM15 deposit',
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
              runSpacing: 4,
              children: [
                Text(
                  b.customer.name,
                  style: text.titleSmall?.copyWith(fontSize: 17),
                ),
                StatusLabel.appointment(a.status),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  b.service.name,
                  style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(' · ', style: text.labelLarge),
                Text(
                  formatDate(toMyt(a.startAt)),
                  style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  formatTimeRange(a.startAt, a.endAt),
                  style: text.bodySmall,
                ),
                Text(' · WhatsApp request', style: text.bodySmall),
              ],
            ),
            if (!_isCancellation) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusLabel.deposit(a.depositStatus),
                  StatusLabel(
                    a.depositStatus == DepositStatus.unpaid
                        ? 'Slot not held'
                        : 'Slot held for 24 hours',
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(switch (a.depositStatus) {
                DepositStatus.proofUploaded => 'Deposit proof uploaded · Verify in Touch ’n Go before confirming.',
                DepositStatus.received => 'RM15 deposit received.',
                DepositStatus.unpaid =>
                  'RM15 unpaid · Verify in Touch ’n Go before confirming.',
              }, style: text.bodySmall),
            ],
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: c.dangerSoft,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Allergy alert',
                    style: text.labelMedium?.copyWith(
                      color: c.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    allergy != null
                        ? '$allergy sensitivity recorded.'
                        : 'Allergy information not provided.',
                    style: text.bodySmall?.copyWith(color: c.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (largeText)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  acceptButton,
                  const SizedBox(height: ManisSpace.s2),
                  rejectButton,
                ],
              )
            else
              Row(
                children: [
                  Expanded(child: rejectButton),
                  const SizedBox(width: ManisSpace.s2),
                  Expanded(child: acceptButton),
                ],
              ),
            if (_saving) ...[
              const SizedBox(height: ManisSpace.s2),
              Center(
                child: Semantics(
                  label: 'Saving',
                  child: const CupertinoActivityIndicator(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
