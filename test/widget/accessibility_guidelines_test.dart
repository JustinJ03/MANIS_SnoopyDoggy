import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  Future<void> check(
    WidgetTester tester, {
    String? tab,
    bool signedIn = true,
  }) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, signedIn: signedIn);
    if (tab != null) await goTab(tester, tab);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  }

  testWidgets('SUS-T01: Login has labelled, 48 dp tap targets', (tester) async {
    await check(tester, signedIn: false);
  });

  testWidgets('SUS-T01: Schedule has labelled, 48 dp tap targets', (
    tester,
  ) async {
    await check(tester);
  });

  testWidgets('SUS-T01: Requests has labelled, 48 dp tap targets', (
    tester,
  ) async {
    await check(tester, tab: 'Requests');
    await check(tester, tab: 'Inventory');
  });

  testWidgets('SUS-T01: More has labelled, 48 dp tap targets', (tester) async {
    await check(tester, tab: 'More');
  });
}
