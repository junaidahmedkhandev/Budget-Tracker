import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/analytics/analytics.dart';
import 'package:kitaab/core/analytics/analytics_event.dart';
import 'package:kitaab/core/analytics/analytics_queue.dart';
import 'package:kitaab/core/analytics/posthog_transport.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/local_settings.dart';

import '../../helpers/fake_analytics.dart';

/// The analytics client (PLAN §14.1, ADR-0004's amendment) with a fake
/// transport: the consent gate, the install ID, the queue, batching, retry
/// and drop, and opting out.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  final installed = DateTime(2026, 12, 1, 10);
  late AppDatabase db;
  late LocalSettingsStore settings;
  late AnalyticsQueue queue;
  late FakeAnalyticsTransport transport;
  late int transportsBuilt;
  var isGuest = true;
  var lang = 'en';

  Analytics client({
    String? key = testPosthogKey,
    int flushAt = 20,
    int batchSize = 50,
    int maxAttempts = 10,
  }) {
    final analytics = Analytics(
      projectKey: key,
      appVersion: '0.1.0',
      settings: settings,
      queue: queue,
      transport: () {
        transportsBuilt++;
        return transport;
      },
      context: () => (lang: lang, isGuest: isGuest),
      readOsMajor: () async => 13,
      random: _NoJitter(),
      flushAt: flushAt,
      batchSize: batchSize,
      maxAttempts: maxAttempts,
      watchLifecycle: false,
    );
    addTearDown(analytics.dispose);
    return analytics;
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    settings = LocalSettingsStore(db);
    queue = AnalyticsQueue(db);
    transport = FakeAnalyticsTransport();
    transportsBuilt = 0;
    isGuest = true;
    lang = 'en';
    await settings.write(SettingsKeys.installDate, '2026-12-01');
  });

  tearDown(() => db.close());

  Future<Map<String, String>> kv() => settings.readAll();

  group('nothing without consent', () {
    test('before start: no event is queued, no ID, no transport', () async {
      final analytics = client();

      await analytics.languageChanged('ur');
      await analytics.signedIn(method: SignInMethod.email, created: false);
      await analytics.forcedUpdateShown();
      await analytics.onboardingCompleted(
        signedIn: false,
        skipped: const {},
        duration: Duration.zero,
      );
      await analytics.flush();

      expect(await queue.count(), 0);
      expect(transportsBuilt, 0);
      expect(await kv(), isNot(contains(SettingsKeys.installId)));
      expect(analytics.isRunning, isFalse);
    });

    test('without a project key, start does nothing at all', () async {
      final analytics = client(key: null);

      await analytics.start();
      await analytics.languageChanged('ur');

      expect(analytics.isRunning, isFalse);
      expect(transportsBuilt, 0);
      expect(await queue.count(), 0);
      expect(await kv(), isNot(contains(SettingsKeys.installId)));
    });

    test('launch without consent starts nothing', () async {
      final analytics = client();

      await analytics.launch(consented: false);

      expect(analytics.isRunning, isFalse);
      expect(transportsBuilt, 0);
    });

    test('launch without consent deletes an ID and events an unfinished '
        'opt-out left', () async {
      await settings.write(SettingsKeys.installId, 'left-behind');
      await queue.add((
        uuid: '01940000-0000-7000-8000-000000000009',
        name: 'app_opened',
        properties: const {},
        createdAt: DateTime.utc(2026, 12, 18),
      ));

      await client().launch(consented: false);

      expect(await kv(), isNot(contains(SettingsKeys.installId)));
      expect(await queue.count(), 0);
    });
  });

  group('the install ID', () {
    test(
      'start makes a random UUIDv4, the distinct_id of every event',
      () async {
        final analytics = client();

        await analytics.start();
        await analytics.languageChanged('ur');
        await analytics.flush();

        final id = (await kv())[SettingsKeys.installId]!;
        expect(
          id,
          matches(
            RegExp('^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'),
          ),
        );
        expect(transport.batches.single.distinctId, id);
      },
    );

    test('is kept across starts of the app', () async {
      await client().start();
      final first = (await kv())[SettingsKeys.installId];

      final again = client();
      await again.start();

      expect((await kv())[SettingsKeys.installId], first);
    });

    test('turning off deletes it and every waiting event; on again makes '
        'a new one', () async {
      final analytics = client();
      await analytics.start();
      final first = (await kv())[SettingsKeys.installId];
      await analytics.languageChanged('ur');
      expect(await queue.count(), 1);

      await analytics.stop();

      expect(analytics.isRunning, isFalse);
      expect(transport.closed, isTrue);
      expect(await kv(), isNot(contains(SettingsKeys.installId)));
      expect(await queue.count(), 0);

      await analytics.start();
      final second = (await kv())[SettingsKeys.installId];
      expect(second, isNotNull);
      expect(second, isNot(first));
    });
  });

  group('each event', () {
    test("carries PLAN §14.2's common properties and no GeoIP", () async {
      isGuest = false;
      lang = 'ur';
      final analytics = client();
      await withClock(Clock.fixed(DateTime(2026, 12, 19, 9)), () async {
        await analytics.start();
        await analytics.languageChanged('ur');
      });
      await analytics.flush();

      final event = transport.events.single;
      expect(event.name, 'settings_changed');
      expect(event.properties, {
        'app_version': '0.1.0',
        'os_major': 13,
        'lang': 'ur',
        'is_guest': false,
        'days_since_install': 18,
        'setting': 'language',
        'value': 'ur',
        r'$geoip_disable': true,
      });
      expect(
        event.uuid,
        matches(RegExp('^[0-9a-f]{8}-[0-9a-f]{4}-7')),
        reason: 'UUIDv7',
      );
    });

    test('days_since_install stops at 365', () async {
      final analytics = client();
      await withClock(
        Clock.fixed(installed.add(const Duration(days: 900))),
        () async {
          await analytics.start();
          await analytics.crashReportingChanged(enabled: false);
        },
      );
      await analytics.flush();

      expect(transport.events.single.properties['days_since_install'], 365);
    });

    test('launch with consent sends app_opened as the cold start', () async {
      final analytics = client();
      await analytics.launch(consented: true);
      await analytics.flush();

      expect(analytics.isRunning, isTrue);

      expect(
        transport.named('app_opened').single.properties['cold_start'],
        true,
      );
    });
  });

  group('sign-ins', () {
    test('a sign-in, a Google sign-up after onboarding as a guest', () async {
      final analytics = client();
      await analytics.start();
      await settings.write(
        SettingsKeys.onboardingCompletedAt,
        '2026-12-01T10:00:00.000Z',
      );

      await analytics.signedIn(method: SignInMethod.email, created: false);
      await analytics.signedIn(method: SignInMethod.google, created: true);
      await analytics.flush();

      expect(
        transport.named('sign_in_completed').single.properties['method'],
        'email',
      );
      final signUp = transport.named('sign_up_completed').single.properties;
      expect(signUp['method'], 'google');
      expect(signUp['from_guest'], true);
    });

    test('a sign-up during onboarding is not from a guest', () async {
      final analytics = client();
      await analytics.start();

      await analytics.signedIn(method: SignInMethod.email, created: true);
      await analytics.flush();

      expect(
        transport.named('sign_up_completed').single.properties['from_guest'],
        false,
      );
    });

    test('a sign-in before consent is not sent, but onboarding_completed '
        'names its method', () async {
      final analytics = client();
      await analytics.signedIn(method: SignInMethod.google, created: false);
      await analytics.start();

      await analytics.onboardingCompleted(
        signedIn: true,
        skipped: {OnboardingStepName.numberFormat},
        duration: const Duration(seconds: 70),
      );
      await analytics.flush();

      expect(transport.named('sign_in_completed'), isEmpty);
      final completed = transport.named('onboarding_completed').single;
      expect(completed.properties['mode'], 'account');
      expect(completed.properties['auth_method'], 'google');
      expect(completed.properties['skipped_steps'], ['number_format']);
      expect(completed.properties['duration_s'], 70);
    });
  });

  group('forced_update_shown', () {
    test('once per app session', () async {
      final analytics = client();
      await analytics.start();

      await analytics.forcedUpdateShown();
      await analytics.forcedUpdateShown();
      await analytics.flush();

      expect(transport.named('forced_update_shown'), hasLength(1));
    });

    test('shown before analytics started: sent when it starts', () async {
      final analytics = client();
      await analytics.forcedUpdateShown();

      await analytics.start();
      await pumpEventQueue();
      await analytics.flush();

      expect(transport.named('forced_update_shown'), hasLength(1));
    });
  });

  group('sending', () {
    test('waits until flushAt events are queued, then sends them', () async {
      final analytics = client(flushAt: 3);
      await analytics.start();

      await analytics.languageChanged('ur');
      await analytics.languageChanged('en');
      await pumpEventQueue();
      expect(transport.batches, isEmpty);

      await analytics.languageChanged('ur');
      await pumpEventQueue();
      expect(transport.events, hasLength(3));
      expect(await queue.count(), 0);
    });

    test('batches hold at most batchSize events, oldest first', () async {
      final analytics = client(batchSize: 2, flushAt: 100);
      await analytics.start();
      for (final enabled in [true, false, true, false, true]) {
        await analytics.crashReportingChanged(enabled: enabled);
      }

      await analytics.flush();

      expect(transport.batches.map((b) => b.events.length), [2, 2, 1]);
      expect(transport.events.map((e) => e.properties['value']), [
        'on',
        'off',
        'on',
        'off',
        'on',
      ]);
      expect(transport.batches.map((b) => b.attempt), [1, 1, 1]);
      expect(transport.batches.map((b) => b.requestId).toSet(), hasLength(3));
    });

    test('a failure that passes keeps the batch; the retry has the same '
        'request ID and the next attempt, after the wait', () async {
      final start = DateTime.utc(2026, 12, 19, 9);
      var now = start;
      await withClock(Clock(() => now), () async {
        transport.answer = (_) => const RetryLater();
        final analytics = client();
        await analytics.start();
        await analytics.languageChanged('ur');

        await analytics.flush();
        expect(await queue.count(), 1);

        // Before the 30 s wait: nothing is sent.
        now = start.add(const Duration(seconds: 20));
        await analytics.flush();
        expect(transport.batches, hasLength(1));

        transport.answer = null;
        now = start.add(const Duration(seconds: 31));
        await analytics.flush();

        expect(transport.batches, hasLength(2));
        expect(transport.batches[1].requestId, transport.batches[0].requestId);
        expect(transport.batches[1].attempt, 2);
        expect(await queue.count(), 0);
      });
    });

    test('the wait doubles, and a longer Retry-After wins', () async {
      final start = DateTime.utc(2026, 12, 19, 9);
      var now = start;
      await withClock(Clock(() => now), () async {
        transport.answer = (_) => const RetryLater();
        final analytics = client();
        await analytics.start();
        await analytics.languageChanged('ur');
        await analytics.flush(); // waits 30 s

        now = start.add(const Duration(seconds: 31));
        await analytics.flush(); // waits 60 s
        now = start.add(const Duration(seconds: 80));
        await analytics.flush();
        expect(transport.batches, hasLength(2));

        transport.answer = (_) =>
            const RetryLater(retryAfter: Duration(minutes: 5));
        now = start.add(const Duration(seconds: 92));
        await analytics.flush(); // waits 5 minutes, more than 120 s
        now = start.add(const Duration(seconds: 92 + 200));
        await analytics.flush();
        expect(transport.batches, hasLength(3));
        now = start.add(const Duration(seconds: 92 + 301));
        await analytics.flush();
        expect(transport.batches, hasLength(4));
      });
    });

    test('only the events PostHog asks to retry are sent again', () async {
      var now = DateTime.utc(2026, 12, 19, 9);
      await withClock(Clock(() => now), () async {
        final analytics = client(flushAt: 100);
        await analytics.start();
        await analytics.languageChanged('ur');
        await analytics.crashReportingChanged(enabled: false);
        await analytics.numberGroupingChanged(DigitGrouping.southAsian);
        transport.answer = (batch) => Delivered({
          batch.events[0].uuid: 'ok',
          batch.events[1].uuid: 'retry',
          batch.events[2].uuid: 'drop',
        });

        await analytics.flush();
        expect(await queue.count(), 1);

        transport.answer = null;
        now = now.add(const Duration(minutes: 1));
        await analytics.flush();

        final retry = transport.batches[1];
        expect(retry.events.single.uuid, transport.batches[0].events[1].uuid);
        expect(retry.requestId, transport.batches[0].requestId);
        expect(retry.attempt, 2);
        expect(await queue.count(), 0);
      });
    });

    test('a refused batch is dropped, and the next goes on', () async {
      final analytics = client(batchSize: 1, flushAt: 100);
      await analytics.start();
      await analytics.languageChanged('ur');
      await analytics.languageChanged('en');
      var first = true;
      transport.answer = (batch) {
        if (first) {
          first = false;
          return const Refused(400);
        }
        return FakeAnalyticsTransport.allOk(batch);
      };

      await analytics.flush();

      expect(transport.batches, hasLength(2));
      expect(await queue.count(), 0);
    });

    test('a batch PostHog keeps asking to retry is dropped after the last '
        'attempt', () async {
      var now = DateTime.utc(2026, 12, 19, 9);
      await withClock(Clock(() => now), () async {
        transport.answer = (_) => const RetryLater();
        final analytics = client(maxAttempts: 3);
        await analytics.start();
        await analytics.languageChanged('ur');

        for (var i = 0; i < 4; i++) {
          await analytics.flush();
          now = now.add(const Duration(minutes: 15));
        }

        expect(transport.batches.map((b) => b.attempt), [1, 2, 3]);
        expect(await queue.count(), 0);
      });
    });

    test('a send in flight when the user opts out is ignored', () async {
      final answer = Completer<TransportOutcome>();
      transport.answer = (_) => answer.future;
      final analytics = client();
      await analytics.start();
      await analytics.languageChanged('ur');

      final flushing = analytics.flush();
      await pumpEventQueue();
      await analytics.stop();
      answer.complete(const Refused(400));
      await flushing;

      expect(await queue.count(), 0);
      expect(await kv(), isNot(contains(SettingsKeys.installId)));
      expect(analytics.isRunning, isFalse);
    });
  });

  test('the queue keeps at most its capacity, dropping the oldest', () async {
    final small = AnalyticsQueue(db, capacity: 3);
    for (var i = 0; i < 5; i++) {
      await small.add((
        uuid: '01940000-0000-7000-8000-00000000000$i',
        name: 'app_opened',
        properties: {'n': i},
        createdAt: DateTime.utc(2026, 12, 19, 9, i),
      ));
    }

    final left = await small.oldest(10);
    expect(left.map((e) => e.properties['n']), [2, 3, 4]);
    expect(AnalyticsQueue(db).capacity, 1000);
  });
}

/// No jitter, so waits are exact.
class _NoJitter implements Random {
  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;

  @override
  int nextInt(int max) => 0;
}
