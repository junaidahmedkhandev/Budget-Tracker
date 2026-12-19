import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/analytics/analytics_providers.dart';
import 'package:kitaab/core/analytics/analytics_queue.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/settings/local_settings.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_analytics.dart';
import '../../helpers/test_app.dart';

/// Analytics through the real screens and providers (PLAN §14, 2D push 4),
/// sending to a fake transport: onboarding's consent, Settings' switch, the
/// settings and sign-in events, and nothing without consent or a key.
void main() {
  Finder key(String name) => find.byKey(Key(name));

  Future<void> tapKey(WidgetTester tester, String name) async {
    await tester.ensureVisible(key(name));
    await tester.tap(key(name));
    await tester.pumpAndSettle();
  }

  late TransportFactorySpy spy;

  setUp(() => spy = TransportFactorySpy(FakeAnalyticsTransport()));

  Future<AccountApp> start(
    WidgetTester tester, {
    bool onboarded = false,
    bool withKey = true,
  }) => pumpAccountApp(
    tester,
    onboarded: onboarded,
    config: withKey ? analyticsTestConfig : null,
    overrides: analyticsOverrides(spy),
    respond: (request) => request.path == '/v1/auth/login'
        ? FakeHttpAdapter.json(tokenPairJson(now: DateTime.now().toUtc()))
        : null,
  );

  /// Sends what's waiting, then stops the client's timer (a widget test may
  /// not end with one running).
  Future<FakeAnalyticsTransport> sent(
    WidgetTester tester,
    AccountApp app,
  ) async {
    final analytics = app.container.read(analyticsProvider);
    await tester.runAsync(analytics.flush);
    analytics.dispose();
    return spy.transport;
  }

  Future<Map<String, String>> kv(WidgetTester tester, AccountApp app) async =>
      (await tester.runAsync(
        () => app.container.read(localSettingsStoreProvider).readAll(),
      ))!;

  Future<int> queued(WidgetTester tester, AccountApp app) async =>
      (await tester.runAsync(
        () => AnalyticsQueue(app.container.read(appDatabaseProvider)).count(),
      ))!;

  group('onboarding', () {
    testWidgets('"Yes, share" starts analytics; onboarding_completed is the '
        'first event', (tester) async {
      final app = await start(tester);
      await tapKey(tester, 'onboarding.continue'); // language
      await tapKey(tester, 'onboarding.continue'); // currency
      await tapKey(tester, 'onboarding.skip'); // number format
      await tapKey(tester, 'onboarding.continue'); // account, as a guest
      await tapKey(tester, 'onboarding.consent.yes');

      expect(spy.keys, [testPosthogKey]);
      expect(await kv(tester, app), contains(SettingsKeys.installId));
      final transport = await sent(tester, app);
      final event = transport.events.single;
      expect(event.name, 'onboarding_completed');
      expect(event.properties['mode'], 'guest');
      expect(event.properties['auth_method'], 'none');
      expect(event.properties['skipped_steps'], ['number_format']);
      expect(event.properties['starting_accounts'], 0);
      expect(event.properties['budget_set'], false);
      expect(event.properties['duration_s'], inInclusiveRange(0, 600));
      expect(event.properties['is_guest'], true);
      expect(event.properties['lang'], 'en');
      expect(event.properties['os_major'], 13);
    });

    testWidgets('"No, thanks" builds nothing and makes no ID', (tester) async {
      final app = await start(tester);
      for (var i = 0; i < 4; i++) {
        await tapKey(tester, 'onboarding.continue');
      }
      await tapKey(tester, 'onboarding.consent.no');

      expect(spy.keys, isEmpty);
      expect(await kv(tester, app), isNot(contains(SettingsKeys.installId)));
      expect(await queued(tester, app), 0);
    });

    testWidgets('without a project key, "Yes" builds nothing (the choice is '
        'still recorded)', (tester) async {
      final app = await start(tester, withKey: false);
      for (var i = 0; i < 4; i++) {
        await tapKey(tester, 'onboarding.continue');
      }
      await tapKey(tester, 'onboarding.consent.yes');

      expect(spy.keys, isEmpty);
      final saved = await kv(tester, app);
      expect(saved[SettingsKeys.analytics], 'true');
      expect(saved, isNot(contains(SettingsKeys.installId)));
      expect(await queued(tester, app), 0);
    });

    testWidgets('a sign-in during onboarding is not sent (no consent yet); '
        'onboarding_completed names its method', (tester) async {
      final app = await start(tester);
      for (var i = 0; i < 3; i++) {
        await tapKey(tester, 'onboarding.continue');
      }
      await tapKey(tester, 'onboarding.signIn');
      await tester.enterText(key('signIn.email'), 'someone@example.com');
      await tester.enterText(key('signIn.password'), 'correct horse battery');
      await tapKey(tester, 'signIn.submit');
      await tapKey(tester, 'onboarding.consent.yes');

      final transport = await sent(tester, app);
      expect(transport.events.map((e) => e.name), ['onboarding_completed']);
      final properties = transport.events.single.properties;
      expect(properties['mode'], 'account');
      expect(properties['auth_method'], 'email');
      expect(properties['skipped_steps'], isEmpty);
      expect(properties['is_guest'], false);
    });
  });

  group('Settings', () {
    testWidgets('with the switch on, enum settings send settings_changed; '
        'off deletes the ID and the waiting events', (tester) async {
      final app = await start(tester, onboarded: true);
      await app.go(tester, Routes.settings);

      await tapKey(tester, 'settings.shareUsage');
      expect(spy.keys, [testPosthogKey]);
      expect(await kv(tester, app), contains(SettingsKeys.installId));

      await tapKey(tester, 'settings.numberFormat');
      await tapKey(tester, 'grouping.southAsian');
      await tapKey(tester, 'settings.crashReports');
      await tapKey(tester, 'settings.language');
      await tapKey(tester, 'language.ur');
      expect(await queued(tester, app), 3);

      await tapKey(tester, 'settings.shareUsage');
      expect(await kv(tester, app), isNot(contains(SettingsKeys.installId)));
      expect(await queued(tester, app), 0);
      expect(spy.transport.closed, isTrue);
      expect(spy.transport.batches, isEmpty);
    });

    testWidgets('the settings events, as sent', (tester) async {
      final app = await start(tester, onboarded: true);
      await app.go(tester, Routes.settings);
      await tapKey(tester, 'settings.shareUsage');

      await tapKey(tester, 'settings.numberFormat');
      await tapKey(tester, 'grouping.southAsian');
      await tapKey(tester, 'settings.crashReports');
      await tapKey(tester, 'settings.language');
      await tapKey(tester, 'language.ur');
      // Choosing the current value again changes nothing, and sends nothing.
      await tapKey(tester, 'settings.language');
      await tapKey(tester, 'language.ur');

      final transport = await sent(tester, app);
      expect(
        transport
            .named('settings_changed')
            .map((e) => (e.properties['setting'], e.properties['value'])),
        [
          ('number_grouping', 'south_asian'),
          ('crash_reporting', 'off'),
          ('language', 'ur'),
        ],
      );
      expect(transport.events.last.properties['lang'], 'ur');
    });

    testWidgets('a sign-in after consent sends sign_in_completed', (
      tester,
    ) async {
      final app = await start(tester, onboarded: true);
      await app.go(tester, Routes.settings);
      await tapKey(tester, 'settings.shareUsage');

      await app.go(tester, Routes.signIn);
      await tester.enterText(key('signIn.email'), 'someone@example.com');
      await tester.enterText(key('signIn.password'), 'correct horse battery');
      await tapKey(tester, 'signIn.submit');

      final transport = await sent(tester, app);
      final event = transport.named('sign_in_completed').single;
      expect(event.properties['method'], 'email');
      expect(event.properties['is_guest'], false);
    });
  });

  testWidgets('the forced-update screen sends forced_update_shown once, '
      'also when analytics starts after it showed', (tester) async {
    final app = await pumpAccountApp(
      tester,
      config: analyticsTestConfig,
      overrides: analyticsOverrides(spy),
      settings: {
        SettingsKeys.remoteConfig: cachedConfigSetting(
          minSupportedVersion: '9.0.0',
        ),
      },
    );
    expect(find.text('Update required'), findsOneWidget);
    final analytics = app.container.read(analyticsProvider);

    await tester.runAsync(analytics.start);
    await tester.runAsync(analytics.forcedUpdateShown);

    final transport = await sent(tester, app);
    expect(transport.named('forced_update_shown'), hasLength(1));
  });
}
