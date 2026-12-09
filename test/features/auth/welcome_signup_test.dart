import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_application_1/repositories/mock/mock_repositories.dart';
import 'package:flutter_application_1/repositories/mock/seed.dart';
import 'package:flutter_application_1/repositories/repositories.dart';

import '../../helpers.dart';

Finder hint(String text) => find.widgetWithText(TextFormField, text);

void main() {
  group('MockAuthRepository.signUp', () {
    test('creates the account and signs in', () async {
      final repo = MockAuthRepository();
      final signedIn = await repo.signUp(
        name: 'Cashlyn',
        email: 'new@example.com',
        password: 'secret123',
      );
      expect(signedIn, isTrue);
      expect(repo.isSignedIn, isTrue);
    });

    test('rejects an email that already has an account', () async {
      final repo = MockAuthRepository();
      expect(
        repo.signUp(name: 'Dup', email: mockOwnerEmail, password: 'secret123'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.kind,
            'kind',
            AuthFailureKind.emailTaken,
          ),
        ),
      );
    });
  });

  testWidgets('signed-out users land on Welcome with both choices', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: false);
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    expect(
      find.widgetWithText(OutlinedButton, 'Create account'),
      findsOneWidget,
    );
    expect(find.text('Booking as a customer?'), findsOneWidget);
  });

  testWidgets('Welcome opens Login and Create account', (tester) async {
    await pumpApp(tester, signedIn: false);
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(hint('Enter your email'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(hint('Enter your name'), findsOneWidget);
    expect(hint('Confirm your password'), findsOneWidget);
  });

  testWidgets('Create account validates name, email and matching passwords', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: false);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Create account'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();
    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Use at least 6 characters.'), findsOneWidget);

    await tester.enterText(hint('Enter your name'), 'Cashlyn');
    await tester.enterText(hint('Enter your email'), 'new@example.com');
    await tester.enterText(hint('Enter your password'), 'secret123');
    await tester.enterText(hint('Confirm your password'), 'different');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();
    expect(find.text('Passwords do not match.'), findsOneWidget);
  });

  testWidgets('a valid sign-up lands on Schedule', (tester) async {
    await pumpApp(tester, signedIn: false);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(hint('Enter your name'), 'Cashlyn');
    await tester.enterText(hint('Enter your email'), 'new@example.com');
    await tester.enterText(hint('Enter your password'), 'secret123');
    await tester.enterText(hint('Confirm your password'), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('an existing email shows an inline error', (tester) async {
    await pumpApp(tester, signedIn: false);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(hint('Enter your name'), 'Dup');
    await tester.enterText(hint('Enter your email'), mockOwnerEmail);
    await tester.enterText(hint('Enter your password'), 'secret123');
    await tester.enterText(hint('Confirm your password'), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(
      find.text('An account with this email already exists.'),
      findsOneWidget,
    );
    expect(find.byType(NavigationBar), findsNothing);
  });
}
