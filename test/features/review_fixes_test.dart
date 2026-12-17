import 'dart:convert';

import 'package:flutter_application_1/models/appointment.dart';
import 'package:flutter_application_1/models/customer.dart';
import 'package:flutter_application_1/models/enums.dart';
import 'package:flutter_application_1/models/sale.dart';
import 'package:flutter_application_1/providers/data_providers.dart';
import 'package:flutter_application_1/repositories/mock/mock_repositories.dart';
import 'package:flutter_application_1/repositories/mock/seed.dart';
import 'package:flutter_application_1/repositories/repositories.dart';
import 'package:flutter_application_1/repositories/supabase_repositories.dart';
import 'package:flutter_application_1/screens/schedule/schedule_screen.dart';
import 'package:flutter_application_1/services/chatbot_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';

import '../helpers.dart';

class _FailingSalesRepository implements SalesRepository {
  @override
  Future<List<Sale>> forMonth(DateTime mytMonth) async {
    throw Exception('Offline');
  }

  @override
  Future<List<Sale>> forCustomer(String customerId) async => const [];

  @override
  Future<Sale> record(Sale sale) {
    throw UnimplementedError();
  }
}

void main() {
  testWidgets(
    'Finding 1: dark mode meets WCAG 2.2 AA contrast across blush pills, action buttons, and delete-slot dialog',
    (tester) async {
      final semantics = tester.ensureSemantics();
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      final bot = FakeBotAdmin();
      await pumpApp(
        tester,
        size: const Size(390, 844),
        overrides: [botAdminRepositoryProvider.overrideWithValue(bot)],
      );

      Future<void> checkContrast(String screen) async {
        await expectLater(
          tester,
          meetsGuideline(textContrastGuideline),
          reason: 'Dark mode contrast on $screen',
        );
      }

      // Schedule + Delete slot dialog (c.danger button).
      await checkContrast('Schedule');
      final slotMenu = find.byTooltip('Slot options for 8:00 AM – 10:00 AM');
      await tester.ensureVisible(slotMenu);
      await tester.pumpAndSettle();
      await tester.tap(slotMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Slot'));
      await tester.pumpAndSettle();
      await checkContrast('Delete slot dialog');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();

      // Requests (+ Create manual booking on c.blush).
      await goTab(tester, 'Requests');
      await checkContrast('Requests');

      // Inventory (selected filter pill on c.blush).
      await goTab(tester, 'Inventory');
      await checkContrast('Inventory');

      // Customers (customer count pill on c.blush).
      await goTab(tester, 'Customers');
      await checkContrast('Customers');

      // More -> Services (Active filter pill + Edit button on c.blush).
      await goTab(tester, 'More');
      await tester.tap(find.text('Services'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Active (5)'));
      await tester.pumpAndSettle();
      await checkContrast('Services');
      await tester.pageBack();
      await tester.pumpAndSettle();

      // More -> Bot Logs & FAQ (selected tab + Update FAQ -> on c.blush).
      await tester.tap(find.text('Bot Logs & FAQ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wrong').first);
      await tester.pumpAndSettle();
      await checkContrast('Bot Logs & FAQ');
      await tester.pageBack();
      await tester.pumpAndSettle();

      // More -> Help -> Review booking requests (numbered step circles on c.blush).
      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review booking requests'));
      await tester.pumpAndSettle();
      await checkContrast('Help article');

      semantics.dispose();
    },
  );

  test('Finding 2: SupabaseCustomerRepository.delete clears chat_messages and nullifies notifications before deleting customer', () async {
    final calls = <String>[];
    final mockHttp = MockClient((req) async {
      calls.add(
        '${req.method} ${req.url.path}?customer_id=${req.url.queryParameters['customer_id']}',
      );
      return http.Response(
        '[]',
        200,
        request: req,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: mockHttp,
    );
    final repo = SupabaseCustomerRepository(client);

    await repo.delete('cus-1');

    expect(
      calls,
      equals([
        'DELETE /rest/v1/customer_profiles?customer_id=eq.cus-1',
        'DELETE /rest/v1/chat_messages?customer_id=eq.cus-1',
        'PATCH /rest/v1/notifications?customer_id=eq.cus-1',
        'PATCH /rest/v1/appointments?customer_id=eq.cus-1',
        'DELETE /rest/v1/customers?customer_id=eq.cus-1',
      ]),
    );
  });

  testWidgets(
    'Finding 3: Schedule Calendar/List switch does not wrap or clip at 360 dp, 2x text',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, size: const Size(360, 740), textScale: 2);

      final calText = find.text('Calendar');
      final calButton = find.bySemanticsLabel('Calendar view');
      expect(calText, findsOneWidget);
      expect(calButton, findsOneWidget);

      final textSize = tester.getSize(calText);
      final buttonSize = tester.getSize(calButton);
      // Single-line 12px * 2 = 24px text height is ~32 dp, never multi-line (> 44) or taller than its button.
      expect(textSize.height, lessThanOrEqualTo(40));
      expect(buttonSize.height, greaterThanOrEqualTo(textSize.height));
      expect(buttonSize.width, greaterThanOrEqualTo(textSize.width));
      semantics.dispose();
    },
  );

  testWidgets(
    'Finding 4: SaleRecordedView with proof photo renders without overflow at 360 dp, 2x text',
    (tester) async {
      // Mock ImagePicker so tapping '+ Add photo' returns a path and sets hasImage = true.
      final channel = MethodChannel('plugins.flutter.io/image_picker');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'pickImage') {
              return 'test/fixtures/fake_photo.png';
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      await pumpApp(tester, size: const Size(360, 740), textScale: 2);

      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go('/appointments/apt-1');
      await tester.pumpAndSettle();

      final detailScroll = find.byType(Scrollable).first;
      final selectPayment = find.text('Select Payment');
      await tester.scrollUntilVisible(
        selectPayment,
        250,
        scrollable: detailScroll,
      );
      await tester.ensureVisible(selectPayment);
      await tester.pumpAndSettle();
      await tester.tap(selectPayment);
      await tester.pumpAndSettle();
      final tngOption = find.text('Touch ’n Go eWallet');
      await tester.scrollUntilVisible(tngOption, 200, scrollable: detailScroll);
      await tester.ensureVisible(tngOption);
      await tester.pumpAndSettle();
      await tester.tap(tngOption);
      await tester.pumpAndSettle();

      final addPhoto = find.text('+ Add photo');
      await tester.scrollUntilVisible(addPhoto, 250, scrollable: detailScroll);
      await tester.ensureVisible(addPhoto);
      await tester.pumpAndSettle();
      await tester.tap(addPhoto);
      await tester.pumpAndSettle();

      final submit = find.text('Mark completed & record sale');
      await tester.scrollUntilVisible(submit, 250, scrollable: detailScroll);
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(find.text('Sale Recorded'), findsOneWidget);
      final pictureTitle = find.text('Nail-art picture');
      await tester.scrollUntilVisible(
        pictureTitle,
        250,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(pictureTitle, findsOneWidget);
    },
  );

  testWidgets(
    'Finding 5: RequestsScreen shows proof-uploaded helper copy instead of RM15 unpaid when deposit proof is uploaded',
    (tester) async {
      final seeded = seedAppointments().map((a) {
        if (a.appointmentId == 'apt-2') {
          return Appointment(
            appointmentId: a.appointmentId,
            customerId: a.customerId,
            serviceId: a.serviceId,
            startAt: a.startAt,
            endAt: a.endAt,
            status: AppointmentStatus.pending,
            depositStatus: DepositStatus.proofUploaded,
          );
        }
        return a;
      }).toList();

      await pumpApp(
        tester,
        overrides: [
          appointmentRepositoryProvider.overrideWithValue(
            MockAppointmentRepository(seeded),
          ),
        ],
      );
      await goTab(tester, 'Requests');

      expect(
        inCard(
          'Tan Mei Ling',
          find.text(
            'Deposit proof uploaded · Verify in Touch ’n Go before confirming.',
          ),
        ),
        findsOneWidget,
      );
      expect(
        inCard('Tan Mei Ling', find.textContaining('RM15 unpaid')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Finding 6: Cash SaleRecordedView shows exact due amount and RM 0.00 change unless custom tendered amount is entered',
    (tester) async {
      await pumpApp(tester);
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go('/appointments/apt-1'); // Gel Manicure, RM 60.00
      await tester.pumpAndSettle();

      await tester.tap(find.text('Select Payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cash'));
      await tester.pumpAndSettle();

      final submit = find.text('Mark completed & record sale');
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(find.text('Sale Recorded'), findsOneWidget);
      expect(find.text('RM 100.00'), findsNothing);
      expect(find.text('RM 40.00'), findsNothing);
      expect(find.text('RM 0.00'), findsOneWidget);
    },
  );

  testWidgets(
    'Finding 7: CustomersScreen directory banner accurately describes all salon customers',
    (tester) async {
      await pumpApp(tester);
      await goTab(tester, 'Customers');

      expect(find.text('Salon customers'), findsOneWidget);
      expect(
        find.text('Customers who have completed at least one salon service.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Finding 8: CustomerReceiptScreen shows offline/unavailable notice when monthSalesProvider fails',
    (tester) async {
      await pumpApp(
        tester,
        overrides: [
          salesRepositoryProvider.overrideWithValue(_FailingSalesRepository()),
        ],
      );
      await goTab(tester, 'Customers');
      await tester.tap(find.text('Tan Mei Ling'));
      await tester.pumpAndSettle();

      final receiptBtn = find.text('View receipt ›').first;
      await tester.ensureVisible(receiptBtn);
      await tester.pumpAndSettle();
      await tester.tap(receiptBtn);
      await tester.pumpAndSettle();

      expect(find.text('Booking Receipt'), findsOneWidget);
      expect(find.textContaining('Recorded sale unavailable'), findsOneWidget);
    },
  );

  testWidgets(
    'Finding 9: ScheduleScreen slot delete guards context.mounted if unmounted while dialog is open',
    (tester) async {
      mockLatency = Duration.zero;
      final showSchedule = ValueNotifier(true);
      addTearDown(showSchedule.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ValueListenableBuilder<bool>(
              valueListenable: showSchedule,
              builder: (_, visible, _) =>
                  visible ? const ScheduleScreen() : const Scaffold(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final slotMenu = find.byTooltip('Slot options for 8:00 AM – 10:00 AM');
      await tester.ensureVisible(slotMenu);
      await tester.pumpAndSettle();
      await tester.tap(slotMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Slot'));
      await tester.pumpAndSettle();

      // Unmount ScheduleScreen while the confirmation dialog remains open on Navigator.
      showSchedule.value = false;
      await tester.pumpAndSettle();

      expect(find.byType(ScheduleScreen), findsNothing);
      expect(find.text('Delete slot'), findsOneWidget);

      await tester.tap(find.text('Delete slot'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Finding 10: ChatbotScreen search inputs retain text across Chat Logs and FAQ Entries tab switches',
    (tester) async {
      await pumpApp(
        tester,
        overrides: [
          botAdminRepositoryProvider.overrideWithValue(FakeBotAdmin()),
        ],
      );
      await goTab(tester, 'More');
      await tester.tap(find.text('Bot Logs & FAQ'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Search customer conversations…'),
        'Message 7',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('FAQ Entries'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chat Logs'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Search customer conversations…'),
      );
      expect(field.controller?.text, 'Message 7');
    },
  );

  test('Finding 11: SupabaseCustomerRepository.save rejects blank phone and requires a single matched row', () async {
    // Unit verification of SupabaseCustomerRepository.save (.select().single() + phone check).
    final mockHttp = MockClient((req) async {
      final accept = req.headers['Accept'] ?? req.headers['accept'] ?? '';
      if (req.url.path == '/rest/v1/customers' && req.method == 'PATCH') {
        if (accept.contains('application/vnd.pgrst.object+json')) {
          return http.Response(
            jsonEncode({
              'code': 'PGRST116',
              'details': 'The result contains 0 rows',
              'hint': null,
              'message':
                  'JSON object requested, multiple (or no) rows returned',
            }),
            406,
            request: req,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          '[]',
          200,
          request: req,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        '[]',
        200,
        request: req,
        headers: {'content-type': 'application/json'},
      );
    });
    final repo = SupabaseCustomerRepository(
      SupabaseClient(
        'https://example.supabase.co',
        'test-anon-key',
        httpClient: mockHttp,
      ),
    );

    await expectLater(
      repo.save(
        const Customer(customerId: 'cus-1', whatsappPhone: '   ', name: 'Aina'),
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.save(
        const Customer(
          customerId: 'missing-id',
          whatsappPhone: '+60123456789',
          name: 'Aina',
        ),
      ),
      throwsA(isA<PostgrestException>()),
    );
  });

  testWidgets('Finding 11: CustomerEditScreen validates WhatsApp number', (
    tester,
  ) async {
    await pumpApp(tester);
    await goTab(tester, 'Customers');
    await tester.tap(find.text('Sarah Lim'));
    await tester.pumpAndSettle();

    final editBtn = find.text('Edit profile and notes');
    await tester.ensureVisible(editBtn);
    await tester.pumpAndSettle();
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('customer_phone_field')),
      '   ',
    );
    final saveBtn = find.text('Save changes');
    await tester.ensureVisible(saveBtn);
    await tester.pumpAndSettle();
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid WhatsApp number.'), findsOneWidget);
  });

  testWidgets(
    'Finding 12: Welcome, Login, and SignUp fit at 360 dp, 2x text without mid-word wrapping',
    (tester) async {
      await pumpApp(
        tester,
        signedIn: false,
        size: const Size(360, 740),
        textScale: 2,
      );

      // MANIS wordmark and Appointments capability heading stay single-line.
      expect(tester.getSize(find.text('MANIS')).height, lessThanOrEqualTo(80));
      expect(
        tester.getSize(find.text('Appointments')).height,
        lessThanOrEqualTo(44),
      );

      // Login and Create account routes also fit at 360 dp, 2x text without overflow.
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      router.go('/login');
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsWidgets);

      router.go('/signup');
      await tester.pumpAndSettle();
      expect(find.text('Create Account'), findsOneWidget);
    },
  );
}
