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

  testWidgets('signed-out users land on Welcome with Log in choice', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: false);
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Create account'), findsNothing);
  });

  testWidgets('Welcome opens Login', (tester) async {
    await pumpApp(tester, signedIn: false);
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(hint('Enter your email'), findsOneWidget);
    expect(hint('Enter your password'), findsOneWidget);
  });
}
