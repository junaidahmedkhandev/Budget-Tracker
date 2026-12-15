import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/component_app.dart';

/// What a form's button shows while a 429's `Retry-After` runs (stop C, F11).
void main() {
  const texts = {
    'en': {
      1: 'Try again in 1 second',
      2: 'Try again in 2 seconds',
      59: 'Try again in 59 seconds',
      60: 'Try again in 1 minute',
      61: 'Try again in 2 minutes',
      120: 'Try again in 2 minutes',
      121: 'Try again in 3 minutes',
      3588: 'Try again in 60 minutes',
    },
    'ur': {
      1: '1 سیکنڈ بعد دوبارہ کوشش کریں',
      2: '2 سیکنڈ بعد دوبارہ کوشش کریں',
      59: '59 سیکنڈ بعد دوبارہ کوشش کریں',
      60: '1 منٹ بعد دوبارہ کوشش کریں',
      61: '2 منٹ بعد دوبارہ کوشش کریں',
      120: '2 منٹ بعد دوبارہ کوشش کریں',
      121: '3 منٹ بعد دوبارہ کوشش کریں',
      3588: '60 منٹ بعد دوبارہ کوشش کریں',
    },
  };

  for (final MapEntry(key: language, value: waits) in texts.entries) {
    testWidgets('a wait shows seconds under a minute, then whole minutes '
        'rounded up ($language)', (tester) async {
      for (final MapEntry(key: seconds, value: text) in waits.entries) {
        await pumpComponent(
          tester,
          ProgressButton(label: 'Send', onPressed: () {}, waitSeconds: seconds),
          urdu: language == 'ur',
        );
        expect(find.text(text), findsOneWidget, reason: '$seconds s');
      }
    });
  }

  testWidgets('the countdown goes from minutes to seconds', (tester) async {
    final app = await pumpAccountApp(
      tester,
      respond: (request) => request.path == '/v1/auth/login'
          ? problemBody(
              429,
              'rate_limited',
              headers: {
                'retry-after': ['61'],
              },
            )
          : null,
    );
    await app.go(tester, Routes.signIn);
    await tester.enterText(
      find.byKey(const Key('signIn.email')),
      'a@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signIn.password')),
      'a long password',
    );
    await tester.tap(find.byKey(const Key('signIn.submit')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Try again in 2 minutes'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Try again in 1 minute'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Try again in 59 seconds'), findsOneWidget);
    await tester.pump(const Duration(seconds: 59));
    expect(find.textContaining('Try again in'), findsNothing);
  });
}
