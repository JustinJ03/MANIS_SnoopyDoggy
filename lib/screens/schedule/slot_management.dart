import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/appointment.dart';
import '../../providers/data_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/readable.dart';
import '../../widgets/sheet_bar.dart';
import '../../widgets/status_label.dart';

/// A displayable free-slot window on one MYT day.
///
/// No `slots` table exists in Supabase (`SlotAvailabilityEngine` computes open
/// windows deterministically from 08:00–21:00 MYT and the 5-booking daily cap),
/// so default open windows are computed from real appointments while manual
/// owner edits/additions/deletions live in session state and are flagged UI-only.
class FreeSlotWindow {
  const FreeSlotWindow({
    required this.id,
    required this.mytDay,
    required this.startMinutes,
    required this.endMinutes,
    this.isCustom = false,
  });

  final String id;
  final DateTime mytDay;
  final int startMinutes;
  final int endMinutes;
  final bool isCustom;

  String get timeLabel =>
      '${formatClock(startMinutes ~/ 60, startMinutes % 60)} – '
      '${formatClock(endMinutes ~/ 60, endMinutes % 60)}';

  FreeSlotWindow copyWith({
    DateTime? mytDay,
    int? startMinutes,
    int? endMinutes,
    bool? isCustom,
  }) => FreeSlotWindow(
    id: id,
    mytDay: mytDay ?? this.mytDay,
    startMinutes: startMinutes ?? this.startMinutes,
    endMinutes: endMinutes ?? this.endMinutes,
    isCustom: isCustom ?? this.isCustom,
  );
}

class UiOnlySlotState {
  const UiOnlySlotState({
    this.custom = const [],
    this.overrides = const {},
    this.hiddenIds = const {},
  });

  final List<FreeSlotWindow> custom;
  final Map<String, FreeSlotWindow> overrides;
  final Set<String> hiddenIds;
}

class UiOnlySlotsNotifier extends Notifier<UiOnlySlotState> {
  var _seq = 0;

  @override
  UiOnlySlotState build() => const UiOnlySlotState();

  void addSlot({
    required DateTime mytDay,
    required int startMinutes,
    required int endMinutes,
  }) {
    final slot = FreeSlotWindow(
      id: 'custom-${++_seq}',
      mytDay: DateTime.utc(mytDay.year, mytDay.month, mytDay.day),
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      isCustom: true,
    );
    state = UiOnlySlotState(
      custom: [...state.custom, slot],
      overrides: state.overrides,
      hiddenIds: state.hiddenIds,
    );
  }

  void updateSlot(
    FreeSlotWindow original, {
    required DateTime mytDay,
    required int startMinutes,
    required int endMinutes,
  }) {
    final normalizedDay = DateTime.utc(mytDay.year, mytDay.month, mytDay.day);
    final updated = original.copyWith(
      mytDay: normalizedDay,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      isCustom: true,
    );
    if (state.custom.any((s) => s.id == original.id)) {
      state = UiOnlySlotState(
        custom: [
          for (final s in state.custom)
            if (s.id == original.id) updated else s,
        ],
        overrides: state.overrides,
        hiddenIds: state.hiddenIds,
      );
    } else {
      state = UiOnlySlotState(
        custom: state.custom,
        overrides: {...state.overrides, original.id: updated},
        hiddenIds: state.hiddenIds,
      );
    }
  }

  void deleteSlot(String id) {
    state = UiOnlySlotState(
      custom: [
        for (final s in state.custom)
          if (s.id != id) s,
      ],
      overrides: {...state.overrides}..remove(id),
      hiddenIds: {...state.hiddenIds, id},
    );
  }
}

final uiOnlySlotsProvider =
    NotifierProvider<UiOnlySlotsNotifier, UiOnlySlotState>(
      UiOnlySlotsNotifier.new,
    );

/// Computes visible free-slot windows for [mytDay] from real [appointments]
/// layered with [uiState] session-only additions, edits, and deletions.
List<FreeSlotWindow> computeVisibleSlots(
  DateTime mytDay,
  Iterable<Appointment> appointments,
  UiOnlySlotState uiState,
) {
  final dayKey = DateTime.utc(mytDay.year, mytDay.month, mytDay.day);
  final remainingCap = freeSlots(appointments);
  final busy = <({int start, int end})>[
    for (final a in appointments)
      if (a.status.holdsSlot)
        (
          start: toMyt(a.startAt).hour * 60 + toMyt(a.startAt).minute,
          end: toMyt(a.endAt).hour * 60 + toMyt(a.endAt).minute,
        ),
  ];

  final generated = <FreeSlotWindow>[];
  const openMin = 8 * 60;
  const closeMin = 21 * 60;
  const slotLength = 120;
  var cursor = openMin;
  while (cursor + slotLength <= closeMin && generated.length < remainingCap) {
    final end = cursor + slotLength;
    final overlaps = busy.any((b) => cursor < b.end && end > b.start);
    if (!overlaps) {
      final id = 'auto-${dayKey.toIso8601String()}-$cursor';
      if (!uiState.hiddenIds.contains(id)) {
        final overridden = uiState.overrides[id];
        if (overridden == null) {
          generated.add(
            FreeSlotWindow(
              id: id,
              mytDay: dayKey,
              startMinutes: cursor,
              endMinutes: end,
            ),
          );
        } else if (overridden.mytDay == dayKey) {
          generated.add(overridden);
        }
      }
      cursor = end + 30;
    } else {
      cursor += 30;
    }
  }

  // Include overrides moved onto this day from another day + custom slots.
  final movedHere = [
    for (final entry in uiState.overrides.entries)
      if (!uiState.hiddenIds.contains(entry.key) &&
          entry.value.mytDay == dayKey &&
          !generated.any((g) => g.id == entry.key))
        entry.value,
  ];
  final customToday = [
    for (final c in uiState.custom)
      if (!uiState.hiddenIds.contains(c.id) && c.mytDay == dayKey) c,
  ];

  final all = [...generated, ...movedHere, ...customToday]
    ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
  return all;
}

/// Banner flagging session-only free-slot customization (no Supabase table).
class UiOnlySlotBanner extends StatelessWidget {
  const UiOnlySlotBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(ManisSpace.s3),
      decoration: BoxDecoration(
        color: c.blushSoft,
        borderRadius: BorderRadius.circular(ManisRadius.sm),
        border: Border.all(color: c.line),
      ),
      child: Text(
        'UI-only preview: custom slot edits stay in this session. '
        'Live booking availability is computed automatically from '
        'Confirmed bookings (8:00 AM – 9:00 PM).',
        style: text.bodySmall?.copyWith(color: c.ink),
      ),
    );
  }
}

/// UI-02H · Delete slot confirmation modal matching Figma frame `165:241`.
Future<bool> confirmDeleteSlotDialog(
  BuildContext context,
  FreeSlotWindow slot,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final c = ManisColors.of(dialogContext);
        final text = Theme.of(dialogContext).textTheme;
        return Dialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'SCHEDULE',
                    style: text.labelSmall?.copyWith(color: c.danger),
                  ),
                  const SizedBox(height: ManisSpace.s2),
                  Text('Delete this free slot?', style: text.headlineSmall),
                  const SizedBox(height: ManisSpace.s3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: ManisSpace.s3,
                      vertical: ManisSpace.s3,
                    ),
                    decoration: BoxDecoration(
                      color: c.blushSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: ManisSpace.s2,
                      runSpacing: ManisSpace.s1,
                      children: [
                        Text(slot.timeLabel, style: text.titleSmall),
                        Text(
                          formatDate(slot.mytDay),
                          style: text.labelMedium?.copyWith(color: c.ink),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: ManisSpace.s3),
                  Text(
                    'Customers will no longer be able to request this time. '
                    'This can’t be undone.',
                    style: text.bodyMedium?.copyWith(color: c.inkMuted),
                  ),
                  const SizedBox(height: ManisSpace.s4),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.action,
                            side: BorderSide(color: c.lineStrong),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          style: FilledButton.styleFrom(
                            backgroundColor: c.danger,
                            foregroundColor: c.onAction,
                          ),
                          child: const Text('Delete slot'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ) ??
    false;

/// UI-02D · Manage slots screen (`165:30`).
class ManageSlotsScreen extends ConsumerWidget {
  const ManageSlotsScreen({
    super.key,
    required this.mytDay,
    required this.dayAppointments,
  });

  final DateTime mytDay;
  final List<Appointment> dayAppointments;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final uiSlots = ref.watch(uiOnlySlotsProvider);
    // Follow live bookings so a booking that lands while this is open hides
    // its slot; the list passed in covers loading/error.
    final appointments =
        ref
            .watch(dayBookingsProvider(mytDay))
            .asData
            ?.value
            .map((b) => b.appointment)
            .toList() ??
        dayAppointments;
    final slots = computeVisibleSlots(mytDay, appointments, uiSlots);

    return Scaffold(
      appBar: AppBar(title: const Text('Manage slots')),
      body: Readable(
        builder: (context, insets) => ListView(
          padding: insets,
          children: [
            Text('SCHEDULE / AVAILABILITY', style: text.labelSmall),
            const SizedBox(height: ManisSpace.s1),
            Text('Open slots', style: text.displayMedium),
            const SizedBox(height: ManisSpace.s1),
            Text(
              'Times customers can request when booking.',
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ManisSpace.s3),
            const UiOnlySlotBanner(),
            const SizedBox(height: ManisSpace.s3),
            if (slots.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ManisSpace.s4),
                  child: Text(
                    'No open slots remaining on ${formatDate(mytDay)}.',
                    style: text.bodyMedium,
                  ),
                ),
              )
            else
              for (final slot in slots) ...[
                Card(
                  clipBehavior: Clip.antiAlias,
                  // VoiceOver: one button per slot, like the schedule cards.
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      hint: 'Opens slot details',
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SlotDetailsScreen(
                              slotId: slot.id,
                              initialSlot: slot,
                              dayAppointments: appointments,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: ManisSpace.s3,
                            vertical: ManisSpace.s3,
                          ),
                          // Wrap: at large text the pill and link drop below
                          // the time instead of overflowing.
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: ManisSpace.s2,
                            runSpacing: ManisSpace.s2,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(slot.timeLabel, style: text.titleSmall),
                                  const SizedBox(height: 3),
                                  Text(
                                    formatDate(slot.mytDay),
                                    style: text.bodySmall,
                                  ),
                                ],
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  const StatusLabel(
                                    'Available',
                                    tone: Tone.success,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'View details ›',
                                    style: text.labelMedium?.copyWith(
                                      color: c.action,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: ManisSpace.s2),
            FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SlotFormScreen(initialDay: mytDay),
                ),
              ),
              child: const Text('+ Add slot'),
            ),
          ],
        ),
      ),
    );
  }
}

/// UI-02F · Slot details screen (`165:144`).
class SlotDetailsScreen extends ConsumerWidget {
  const SlotDetailsScreen({
    super.key,
    required this.slotId,
    required this.initialSlot,
    required this.dayAppointments,
  });

  final String slotId;
  final FreeSlotWindow initialSlot;
  final List<Appointment> dayAppointments;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    final uiSlots = ref.watch(uiOnlySlotsProvider);
    final current =
        computeVisibleSlots(
          initialSlot.mytDay,
          dayAppointments,
          uiSlots,
        ).where((s) => s.id == slotId).firstOrNull ??
        uiSlots.overrides[slotId] ??
        uiSlots.custom.where((s) => s.id == slotId).firstOrNull ??
        initialSlot;

    return Scaffold(
      appBar: AppBar(title: const Text('Slot details')),
      body: Readable(
        builder: (context, insets) => ListView(
          padding: insets,
          children: [
            Text('SCHEDULE / AVAILABILITY', style: text.labelSmall),
            const SizedBox(height: ManisSpace.s1),
            Text('Free slot', style: text.displayMedium),
            const SizedBox(height: ManisSpace.s1),
            Text(
              'This time is open for customer requests.',
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ManisSpace.s3),
            const UiOnlySlotBanner(),
            const SizedBox(height: ManisSpace.s3),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(ManisSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StatusLabel('Available', tone: Tone.success),
                    const SizedBox(height: ManisSpace.s3),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: ManisSpace.s2,
                      runSpacing: 2,
                      children: [
                        Text(
                          'Date',
                          style: text.labelMedium?.copyWith(
                            color: c.inkMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          formatDate(current.mytDay),
                          style: text.labelLarge,
                        ),
                      ],
                    ),
                    const SizedBox(height: ManisSpace.s3),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: ManisSpace.s2,
                      runSpacing: 2,
                      children: [
                        Text(
                          'Time period',
                          style: text.labelMedium?.copyWith(
                            color: c.inkMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(current.timeLabel, style: text.labelLarge),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: ManisSpace.s3),
            FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SlotFormScreen(
                    initialDay: current.mytDay,
                    editing: current,
                  ),
                ),
              ),
              child: const Text('Edit slot'),
            ),
            const SizedBox(height: ManisSpace.s3),
            OutlinedButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final ok = await confirmDeleteSlotDialog(context, current);
                if (!ok || !context.mounted) return;
                ref.read(uiOnlySlotsProvider.notifier).deleteSlot(current.id);
                showSnack(messenger, 'Free slot removed (UI-only session).');
                Navigator.of(context).pop();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: c.danger,
                side: BorderSide(color: c.lineStrong),
              ),
              child: const Text('Delete slot'),
            ),
          ],
        ),
      ),
    );
  }
}

/// UI-02E · Add slot (`165:101`) and UI-02G · Edit slot (`165:197`).
class SlotFormScreen extends ConsumerStatefulWidget {
  const SlotFormScreen({super.key, required this.initialDay, this.editing});

  final DateTime initialDay;
  final FreeSlotWindow? editing;

  @override
  ConsumerState<SlotFormScreen> createState() => _SlotFormScreenState();
}

class _SlotFormScreenState extends ConsumerState<SlotFormScreen> {
  late DateTime _day;
  late int _startMinutes;
  late int _endMinutes;
  String? _error;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _day = e?.mytDay ?? widget.initialDay;
    _startMinutes = e?.startMinutes ?? 15 * 60 + 30;
    _endMinutes = e?.endMinutes ?? 17 * 60 + 30;
  }

  Future<void> _pickDate() async {
    var picked = DateTime(_day.year, _day.month, _day.day);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetBar(
              title: 'Pick slot date',
              onDone: () => Navigator.pop(c, true),
            ),
            SizedBox(
              height: 216,
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: picked,
                minimumDate: DateTime(_day.year - 1),
                maximumDate: DateTime(_day.year + 1, 12, 31),
                onDateTimeChanged: (d) => picked = d,
              ),
            ),
          ],
        ),
      ),
    );
    if (ok ?? false) {
      setState(
        () => _day = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final current = isStart ? _startMinutes : _endMinutes;
    var picked = DateTime(2026, 1, 1, current ~/ 60, current % 60);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetBar(
              title: isStart ? 'Start time' : 'End time',
              onDone: () => Navigator.pop(c, true),
            ),
            SizedBox(
              height: 216,
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                minuteInterval: 15,
                initialDateTime: picked,
                onDateTimeChanged: (d) => picked = d,
              ),
            ),
          ],
        ),
      ),
    );
    if (ok ?? false) {
      setState(() {
        final mins = picked.hour * 60 + picked.minute;
        if (isStart) {
          _startMinutes = mins;
        } else {
          _endMinutes = mins;
        }
        _error = null;
      });
    }
  }

  void _submit() {
    if (_endMinutes <= _startMinutes) {
      setState(() => _error = 'The end time must be after the start time.');
      return;
    }
    final notifier = ref.read(uiOnlySlotsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    if (widget.editing case final existing?) {
      notifier.updateSlot(
        existing,
        mytDay: _day,
        startMinutes: _startMinutes,
        endMinutes: _endMinutes,
      );
      showSnack(messenger, 'Free slot updated (UI-only session).');
    } else {
      notifier.addSlot(
        mytDay: _day,
        startMinutes: _startMinutes,
        endMinutes: _endMinutes,
      );
      showSnack(messenger, 'Free slot added (UI-only session).');
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;

    Widget pickerField({
      required String label,
      required String value,
      required VoidCallback onTap,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: text.labelMedium?.copyWith(
            color: c.inkMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          button: true,
          label: '$label: $value',
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 49),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.lineStrong),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(value, style: text.labelLarge)),
                  Icon(
                    CupertinoIcons.chevron_down,
                    size: 16,
                    color: c.inkMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit slot' : 'Add slot')),
      body: Readable(
        builder: (context, insets) => ListView(
          padding: insets,
          children: [
            Text('SCHEDULE / AVAILABILITY', style: text.labelSmall),
            const SizedBox(height: ManisSpace.s1),
            Text(
              _isEditing ? 'Edit availability' : 'New free slot',
              style: text.displayMedium,
            ),
            const SizedBox(height: ManisSpace.s1),
            Text(
              _isEditing
                  ? 'Update the date or time for this slot.'
                  : 'Open a time for customers to request.',
              style: text.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ManisSpace.s3),
            const UiOnlySlotBanner(),
            const SizedBox(height: ManisSpace.s3),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(ManisSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    pickerField(
                      label: 'Date',
                      value: formatDate(_day),
                      onTap: _pickDate,
                    ),
                    const SizedBox(height: ManisSpace.s3),
                    pickerField(
                      label: 'Start time',
                      value: formatClock(
                        _startMinutes ~/ 60,
                        _startMinutes % 60,
                      ),
                      onTap: () => _pickTime(isStart: true),
                    ),
                    const SizedBox(height: ManisSpace.s3),
                    pickerField(
                      label: 'End time',
                      value: formatClock(_endMinutes ~/ 60, _endMinutes % 60),
                      onTap: () => _pickTime(isStart: false),
                    ),
                    const SizedBox(height: ManisSpace.s3),
                    Text(
                      _error ?? 'The end time must be after the start time.',
                      style: text.bodySmall?.copyWith(
                        color: _error != null ? c.danger : c.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: ManisSpace.s3),
            FilledButton(
              onPressed: _submit,
              child: Text(_isEditing ? 'Save changes' : 'Add slot'),
            ),
            const SizedBox(height: ManisSpace.s3),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(foregroundColor: c.action),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
