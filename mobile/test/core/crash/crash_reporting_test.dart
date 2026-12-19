import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/crash/crash_scrubbing.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../helpers/test_app.dart';

class FakeCrashBackend implements CrashBackend {
  final captured = <Object>[];
  int starts = 0;
  int stops = 0;

  @override
  bool get available => true;

  @override
  bool running = false;

  @override
  Future<void> start() async {
    starts++;
    running = true;
  }

  @override
  Future<void> stop() async {
    stops++;
    running = false;
  }

  @override
  Future<void> report(Object error, StackTrace? stackTrace) async {
    if (running) {
      captured.add(error);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('scrubEvent', () {
    test('drops the user, request, server name, message and exception '
        'messages, but keeps types and domain error codes', () {
      final event = SentryEvent(
        user: SentryUser(id: 'u-1', email: 'someone@example.com'),
        request: SentryRequest(url: 'https://api.example/v1/sync?token=x'),
        serverName: 'phone-name',
        message: SentryMessage('Paid Rs 5,000 to Ali for rent'),
        exceptions: [
          SentryException(
            type: 'StateError',
            value: 'Bad state: note "rent for Ali" missing',
          ),
          SentryException(
            type: 'DomainRuleException',
            value: "DomainRuleException(empty_name): 'Ali' is empty",
            throwable: const DomainRuleException('empty_name', 'x'),
          ),
        ],
      );

      final scrubbed = scrubEvent(event, Hint());

      expect(scrubbed.user, isNull);
      expect(scrubbed.request, isNull);
      expect(scrubbed.serverName, isNull);
      expect(scrubbed.message, isNull);
      expect(scrubbed.exceptions!.map((e) => e.type), [
        'StateError',
        'DomainRuleException',
      ]);
      expect(scrubbed.exceptions!.map((e) => e.value), [null, 'empty_name']);
    });

    test('keeps the code of the data error, never its message', () {
      final event = SentryEvent(
        exceptions: [
          SentryException(
            type: 'DatabaseUnavailable',
            value: 'DatabaseUnavailable(database_unavailable:keyUnreadable)',
            throwable: const DatabaseUnavailable(
              DatabaseUnavailableReason.keyUnreadable,
              'Exception encountered',
            ),
          ),
        ],
      );

      expect(
        scrubEvent(event, Hint()).exceptions!.single.value,
        'database_unavailable:keyUnreadable:Exception encountered',
      );
    });

    test('drops console breadcrumbs and strips the rest', () {
      final event = SentryEvent(
        breadcrumbs: [
          Breadcrumb(category: 'console', message: 'amount 5000'),
          Breadcrumb(
            category: 'http',
            message: 'GET /v1/sync',
            data: {
              'method': 'GET',
              'status_code': 200,
              'url': 'https://api.example/v1/config?appVersion=1.4.0',
              'request_body_size': 10,
            },
          ),
          Breadcrumb(
            category: 'ui.click',
            message: 'Ali',
            data: {'label': 'Ali'},
          ),
        ],
      );

      final crumbs = scrubEvent(event, Hint()).breadcrumbs!;

      expect(crumbs.map((c) => c.category), ['http', 'ui.click']);
      expect(crumbs[0].message, isNull);
      expect(crumbs[0].data, {
        'method': 'GET',
        'status_code': 200,
        'url': 'https://api.example/v1/config',
      });
      expect(crumbs[1].message, isNull);
      expect(crumbs[1].data, isNull);
    });

    test('scrubBreadcrumb passes a null through', () {
      expect(scrubBreadcrumb(null, Hint()), isNull);
    });

    // The analytics install ID (PLAN §14.1) never reaches a crash report,
    // wherever a careless error, log line or request puts it.
    test('leaves no trace of the analytics install ID', () {
      const installId = '31c4f9a2-6b7e-4d2a-9f13-5a8e0c7b4d61';
      final event = SentryEvent(
        user: SentryUser(id: installId),
        message: SentryMessage('analytics for $installId'),
        exceptions: [
          SentryException(type: 'StateError', value: 'install $installId'),
        ],
        breadcrumbs: [
          Breadcrumb(category: 'console', message: 'distinct_id $installId'),
          Breadcrumb(
            category: 'http',
            message: 'POST $installId',
            data: {
              'method': 'POST',
              'status_code': 500,
              'url':
                  'https://eu.i.posthog.com/i/v1/$installId'
                  '?distinct_id=$installId#$installId',
              'request_body': '{"distinct_id":"$installId"}',
            },
          ),
          Breadcrumb(
            category: 'analytics',
            message: installId,
            data: {'distinct_id': installId},
          ),
        ],
      );

      final json = jsonEncode(scrubEvent(event, Hint()).toJson());

      expect(json, isNot(contains(installId)));
      expect(json, contains('eu.i.posthog.com'));
    });
  });

  test('the Sentry options send nothing personal, natively either', () {
    final options = SentryFlutterOptions();
    final config = AppConfig(
      flavor: Flavor.staging,
      apiBaseUrl: Uri.parse('https://api.staging.example.org'),
      sentryDsn: 'https://key@o1.ingest.de.sentry.io/1',
    );

    configureSentry(options, config);

    expect(options.dsn, config.sentryDsn);
    expect(options.environment, 'staging');
    expect(options.sendDefaultPii, isFalse);
    expect(options.attachScreenshot, isFalse);
    expect(options.attachViewHierarchy, isFalse);
    expect(options.enableAutoNativeBreadcrumbs, isFalse);
    expect(options.enableTombstone, isFalse);
    expect(options.attachThreads, isFalse);
    expect(options.enableAutoPerformanceTracing, isFalse);
    expect(options.tracesSampleRate, isNull);
    expect(options.replay.sessionSampleRate, isNull);
    expect(options.replay.onErrorSampleRate, isNull);
    expect(options.beforeSend, isNotNull);
    expect(options.beforeBreadcrumb, isNotNull);
  });

  group('CrashReporting', () {
    test(
      'is on by default and starts the backend after the first frame',
      () async {
        final backend = FakeCrashBackend();
        final container = createTestContainer(
          overrides: [crashBackendProvider.overrideWithValue(backend)],
        );

        expect(container.read(crashReportingProvider), isTrue);
        await container.read(crashReportingProvider.notifier).start();
        expect(backend.starts, 1);
      },
    );

    test('stays off when the user turned it off', () async {
      final backend = FakeCrashBackend();
      final container = createTestContainer(
        settings: {SettingsKeys.crashReporting: 'false'},
        overrides: [crashBackendProvider.overrideWithValue(backend)],
      );

      await container.read(crashReportingProvider.notifier).start();
      await container
          .read(crashReportingProvider.notifier)
          .record(StateError('x'), null);

      expect(container.read(crashReportingProvider), isFalse);
      expect(backend.starts, 0);
      expect(backend.captured, isEmpty);
    });

    test('turning it off stops sending and is saved', () async {
      final backend = FakeCrashBackend();
      final container = createTestContainer(
        overrides: [crashBackendProvider.overrideWithValue(backend)],
      );
      final notifier = container.read(crashReportingProvider.notifier);
      await notifier.start();

      await notifier.setEnabled(enabled: false);
      await notifier.record(StateError('after'), null);

      expect(backend.stops, 1);
      expect(backend.captured, isEmpty);
      expect(
        (await container
            .read(localSettingsStoreProvider)
            .readAll())[SettingsKeys.crashReporting],
        'false',
      );

      await notifier.setEnabled(enabled: true);
      await notifier.record(StateError('again'), null);
      expect(backend.captured, hasLength(1));
    });

    test('the Sentry backend is unavailable without a DSN', () {
      final backend = SentryCrashBackend(testAppConfig);
      expect(backend.available, isFalse);
      expect(backend.running, isFalse);
    });
  });

  testWidgets('the switch in Settings turns crash reports off', (tester) async {
    final backend = FakeCrashBackend();
    final container = await pumpApp(
      tester,
      overrides: [crashBackendProvider.overrideWithValue(backend)],
    );
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more.settings')));
    await tester.pumpAndSettle();
    expect(find.text('Send crash reports'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings.crashReports')));
    await tester.pumpAndSettle();

    expect(container.read(crashReportingProvider), isFalse);
    expect(backend.stops, 1);
  });
}
