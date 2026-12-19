import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/main.dart' as app;

import 'support/onboarding_state.dart';

/// Onboarding on the device (PLAN §19 Phase 2 item 5; 2D plan §3): steps 1–4
/// and 7 as a guest, each step timed from the tap to the next step on screen.
/// The under-60 s target is for the full flow, timed once step 6 exists
/// (Phase 5); this records how long the app itself takes for each step.
///
/// Step 7 is answered "No, thanks": no device test sends an analytics event.
///
/// Run with `flutter drive --profile --flavor dev
/// --dart-define-from-file=config/dev.json
/// --driver=test_driver/integration_test.dart
/// --target=integration_test/onboarding_flow_test.dart -d SERIAL`; the times
/// are in build/integration_response_data.json.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('onboarding flow, each step timed', (tester) async {
    final stepMs = <String, int>{};
    final total = Stopwatch()..start();

    Future<void> timed(String step, Finder tap, String next) async {
      await tester.ensureVisible(tap);
      final watch = Stopwatch()..start();
      await tester.tap(tap);
      await tester.pumpAndSettle();
      expect(find.byKey(Key(next)), findsOneWidget, reason: step);
      stepMs[step] = watch.elapsedMilliseconds;
    }

    Finder key(String name) => find.byKey(Key(name));

    await setOnboardingDone(done: false);
    // As in the memory scenario: main() installs the app's last-resort
    // handlers, which would swallow a failing step in profile mode.
    final testOnError = FlutterError.onError;
    final testPlatformOnError = PlatformDispatcher.instance.onError;
    final launch = Stopwatch()..start();
    await app.main();
    FlutterError.onError = testOnError;
    PlatformDispatcher.instance.onError = testPlatformOnError;
    await tester.pumpAndSettle();
    expect(key('onboarding.language'), findsOneWidget);
    stepMs['start to step 1'] = launch.elapsedMilliseconds;

    await timed(
      'choose English',
      key('onboarding.language.en'),
      'onboarding.language',
    );
    await timed(
      '1 language',
      key('onboarding.continue'),
      'onboarding.currency',
    );
    await timed(
      '2 currency',
      key('onboarding.continue'),
      'onboarding.numberFormat',
    );
    await timed(
      '3 number format',
      key('onboarding.continue'),
      'onboarding.account',
    );
    await timed(
      '4 account, as a guest',
      key('onboarding.continue'),
      'onboarding.consent',
    );
    await timed(
      '7 consent, no thanks',
      key('onboarding.consent.no'),
      'nav.home',
    );
    total.stop();

    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('nav.home'))),
    );
    final settings = await container.read(localSettingsStoreProvider).readAll();
    expect(settings, contains(SettingsKeys.onboardingCompletedAt));
    expect(settings[SettingsKeys.analytics], 'false');
    expect(settings, isNot(contains(SettingsKeys.installId)));

    binding.reportData = {
      'kMode': kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug'),
      'stepMs': stepMs,
      'totalMs': total.elapsedMilliseconds,
    };
  });
}
