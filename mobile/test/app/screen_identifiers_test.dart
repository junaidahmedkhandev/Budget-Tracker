import 'package:flutter_test/flutter_test.dart';

import '../helpers/account_app.dart';

/// The semantics identifiers `tool/memory_check.ps1` reads from the phone's
/// screen (Android's resource-id, through `uiautomator dump`) to tell Home
/// from onboarding before it measures (2D plan, memory_check).
void main() {
  testWidgets('Home has nav.home, and no onboarding.step', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpAccountApp(tester);

    expect(find.bySemanticsIdentifier('nav.home'), findsOneWidget);
    expect(find.bySemanticsIdentifier('nav.more'), findsOneWidget);
    expect(find.bySemanticsIdentifier('onboarding.step'), findsNothing);
    handle.dispose();
  });

  testWidgets('onboarding has onboarding.step, and no nav.home', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpAccountApp(tester, onboarded: false);

    expect(find.bySemanticsIdentifier('onboarding.step'), findsOneWidget);
    expect(find.bySemanticsIdentifier('nav.home'), findsNothing);
    handle.dispose();
  });
}
