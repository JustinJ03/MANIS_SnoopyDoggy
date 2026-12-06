import 'package:flutter_application_1/core/widgets/async_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a row-level security refusal reads as a permission problem', () {
    const rls = PostgrestException(
      message:
          'new row violates row-level security policy for table '
          '"customer_profiles"',
      code: '42501',
    );
    final text = formatErrorMessage(rls, 'offline');
    expect(text, contains("isn't allowed"));
    expect(text, isNot(contains('row-level')));
  });

  test('other database errors keep their message', () {
    const other = PostgrestException(message: 'duplicate key', code: '23505');
    expect(formatErrorMessage(other, 'offline'), 'duplicate key');
  });
}
