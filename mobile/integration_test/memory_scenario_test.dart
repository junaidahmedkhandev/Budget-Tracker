import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kitaab/core/platform/memory_policy.dart';
import 'package:kitaab/main.dart' as app;
import 'package:material_ui/material_ui.dart';

import 'support/onboarding_state.dart';

/// The memory scenario (PLAN §3.4, ADR-0026). It drives the real app the way
/// a user would and records the process's resident memory after each step.
/// Inside the app it checks peak RSS; `tool/memory_check.ps1` samples the
/// PSS from outside at the same time.
///
/// The scenario grows each phase (PLAN §3.4). Phase 1: cold start, the five
/// destinations, Urdu and RTL, dark mode and the component gallery, all
/// repeated.
///
/// Run it on a device in profile mode, because memory in debug mode means
/// little. `tool/memory_check.ps1` runs it with `flutter drive --profile`.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('memory scenario', (tester) async {
    final samples = <String, int>{};
    void sample(String step) => samples[step] = ProcessInfo.currentRss;

    Future<void> tapAndSettle(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    // main() installs the app's last-resort handlers, which only log in
    // debug builds. The test framework reports failures through
    // FlutterError.onError, so with the app's handler in place a failing
    // step in profile mode was swallowed and the test still passed (found on
    // the phone at stop point 2). Put the framework's handlers back.
    // The scenario starts on Home: onboarding is marked done in the app's
    // own database first (2D; `flutter drive` may install the app fresh).
    await setOnboardingDone(done: true);
    final testOnError = FlutterError.onError;
    final testPlatformOnError = PlatformDispatcher.instance.onError;
    await app.main();
    FlutterError.onError = testOnError;
    PlatformDispatcher.instance.onError = testPlatformOnError;
    await tester.pumpAndSettle();
    sample('home after cold start');

    const rounds = 3;
    for (var round = 1; round <= rounds; round++) {
      for (final tab in ['Transactions', 'Reports', 'More', 'Home']) {
        await tapAndSettle(find.text(tab).last);
      }
      await tapAndSettle(find.text('Add').last);
      await tapAndSettle(find.byTooltip('Close'));
      sample('round $round: every destination');

      await tapAndSettle(find.text('More').last);
      await tapAndSettle(find.byKey(const Key('more.settings')));
      await tapAndSettle(find.byKey(const Key('settings.language')));
      await tapAndSettle(find.byKey(const Key('language.ur')));
      // Back to More: its tab keeps the screen that was open.
      await tapAndSettle(find.byType(BackButton));
      for (final tab in ['ہوم', 'لین دین', 'رپورٹس', 'مزید']) {
        await tapAndSettle(find.text(tab).last);
      }
      sample('round $round: Urdu, right to left');

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      await tapAndSettle(find.text('ہوم').last);
      sample('round $round: dark mode');
      tester.platformDispatcher.clearPlatformBrightnessTestValue();

      // The dev-only component gallery: every component, flipped through
      // dark, RTL and 2x text, then scrolled end to end.
      await tapAndSettle(find.text('مزید').last);
      await tapAndSettle(find.byKey(const Key('more.gallery')));
      for (final chip in ['gallery.dark', 'gallery.rtl', 'gallery.largeText']) {
        await tapAndSettle(find.byKey(Key(chip)));
      }
      await tester.fling(
        find.byType(ListView).last,
        const Offset(0, -20000),
        5000,
      );
      await tester.pumpAndSettle();
      sample('round $round: component gallery');
      // Not pageBack(): it looks for the tooltip "Back", and the app is in
      // Urdu here, so the tooltip is translated.
      await tapAndSettle(find.byType(BackButton));

      await tapAndSettle(find.byKey(const Key('more.settings')));
      await tapAndSettle(find.byKey(const Key('settings.language')));
      await tapAndSettle(find.byKey(const Key('language.en')));
      await tapAndSettle(find.byType(BackButton));
      await tapAndSettle(find.text('Home').last);
    }

    final maxRss = ProcessInfo.maxRss;
    binding.reportData = {
      'kMode': kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug'),
      'maxRssMb': maxRss >> 20,
      'budgetMaxRssMb': MemoryBudget.scenarioMaxRssBytes >> 20,
      'imageCacheMb':
          PaintingBinding.instance.imageCache.maximumSizeBytes >> 20,
      'rssMbByStep': {
        for (final entry in samples.entries) entry.key: entry.value >> 20,
      },
    };
    expect(
      maxRss,
      lessThanOrEqualTo(MemoryBudget.scenarioMaxRssBytes),
      reason: 'peak RSS above the PLAN §3.4 alarm (ADR-0027)',
    );
  });
}
