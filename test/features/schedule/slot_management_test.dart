import 'package:flutter_application_1/core/theme/manis_theme.dart';
import 'package:flutter_application_1/models/appointment.dart';
import 'package:flutter_application_1/screens/schedule/slot_management.dart';
import 'package:flutter_application_1/repositories/mock/mock_repositories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('UiOnlySlotsNotifier & computeVisibleSlots', () {
    final day = DateTime.utc(2026, 12, 17);

    test('FreeSlotWindow formats timeLabel and copyWith updates fields', () {
      final slot = FreeSlotWindow(
        id: 's1',
        mytDay: day,
        startMinutes: 9 * 60,
        endMinutes: 11 * 60 + 30,
      );
      expect(slot.timeLabel, contains('9:00 AM'));
      expect(slot.timeLabel, contains('11:30 AM'));

      final moved = slot.copyWith(startMinutes: 10 * 60, isCustom: true);
      expect(moved.id, 's1');
      expect(moved.startMinutes, 10 * 60);
      expect(moved.endMinutes, 11 * 60 + 30);
      expect(moved.isCustom, isTrue);
    });

    test('addSlot, updateSlot and deleteSlot manage custom slots', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(uiOnlySlotsProvider.notifier);
      notifier.addSlot(mytDay: day, startMinutes: 9 * 60, endMinutes: 11 * 60);
      var state = container.read(uiOnlySlotsProvider);
      expect(state.custom, hasLength(1));
      final added = state.custom.first;

      notifier.updateSlot(
        added,
        mytDay: day,
        startMinutes: 10 * 60,
        endMinutes: 12 * 60,
      );
      state = container.read(uiOnlySlotsProvider);
      expect(state.custom.single.startMinutes, 10 * 60);
      expect(state.custom.single.endMinutes, 12 * 60);

      notifier.deleteSlot(added.id);
      state = container.read(uiOnlySlotsProvider);
      expect(state.custom, isEmpty);
      expect(state.hiddenIds, contains(added.id));
    });

    test(
      'computeVisibleSlots hides deleted slots and includes custom ones',
      () {
        final custom = FreeSlotWindow(
          id: 'custom-99',
          mytDay: day,
          startMinutes: 15 * 60,
          endMinutes: 17 * 60,
          isCustom: true,
        );
        final visible = computeVisibleSlots(
          day,
          const <Appointment>[],
          UiOnlySlotState(custom: [custom]),
        );
        expect(visible.any((s) => s.id == 'custom-99'), isTrue);

        final afterDelete = computeVisibleSlots(
          day,
          const <Appointment>[],
          UiOnlySlotState(hiddenIds: {'custom-99'}),
        );
        expect(afterDelete.any((s) => s.id == 'custom-99'), isFalse);
      },
    );

    test('updateslot on a non-custom slot stores an override', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final generated = FreeSlotWindow(
        id: 'gen-1',
        mytDay: day,
        startMinutes: 8 * 60,
        endMinutes: 10 * 60,
      );
      container
          .read(uiOnlySlotsProvider.notifier)
          .updateSlot(
            generated,
            mytDay: day,
            startMinutes: 9 * 60,
            endMinutes: 11 * 60,
          );
      final state = container.read(uiOnlySlotsProvider);
      expect(state.overrides['gen-1']?.startMinutes, 9 * 60);
      expect(state.overrides['gen-1']?.isCustom, isTrue);
    });
  });

  group('ManageSlotsScreen widget', () {
    testWidgets('renders Manage slots app bar without errors', (tester) async {
      mockLatency = Duration.zero;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: manisTheme(Brightness.light),
            home: ManageSlotsScreen(
              mytDay: DateTime.utc(2026, 12, 17),
              dayAppointments: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Manage slots'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
