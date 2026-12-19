import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/auth/stored_session.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/platform/clipboard_cleaner.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';

import 'auth_fixtures.dart';
import 'map_auth_secret_store.dart';
import 'test_app.dart';

/// `GET /v1/me`'s answer.
Map<String, Object?> meJson({
  String id = testUserId,
  String email = 'someone@example.com',
  bool emailVerified = true,
  bool hasPassword = true,
  List<Map<String, Object?>> providers = const [],
  String locale = 'en',
}) => {
  'id': id,
  'email': email,
  'emailVerified': emailVerified,
  'hasPassword': hasPassword,
  'providers': providers,
  'locale': locale,
  'createdAt': '2026-12-01T09:00:00Z',
};

/// A ProblemDetails answer.
ResponseBody problemBody(
  int status,
  String code, {
  Map<String, List<String>>? errors,
  Map<String, List<String>> headers = const {},
}) => FakeHttpAdapter.json(
  {
    'status': status,
    'code': code,
    'correlationId': 'corr-1',
    'errors': ?errors,
  },
  status: status,
  headers: headers,
);

/// A `validation_failed` answer with one field code.
ResponseBody fieldProblem(String field, String code) => problemBody(
  400,
  'validation_failed',
  errors: {
    field: [code],
  },
);

/// Counts clears instead of touching the clipboard.
final class CountingClipboard implements ClipboardCleaner {
  int clears = 0;

  @override
  Future<void> clear() async => clears++;
}

/// The app on a fake API, for the account screens: every request is in
/// [requests].
final class AccountApp {
  new _(this.container, this.adapter, this.store, this.clipboard);

  final ProviderContainer container;
  final FakeHttpAdapter adapter;
  final MapAuthSecretStore store;
  final CountingClipboard clipboard;

  List<RequestOptions> get requests => adapter.requests;

  List<RequestOptions> to(String path) =>
      requests.where((r) => r.path == path).toList();

  /// Goes to [location] the way a link or a tap would.
  Future<void> go(WidgetTester tester, String location) async {
    container.read(appRouterProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> push(WidgetTester tester, String location) async {
    unawaited(container.read(appRouterProvider).push<Object?>(location));
    await tester.pumpAndSettle();
  }
}

/// Pumps the app signed in (a stored session) or signed out. [respond]
/// answers first; when it returns null, the defaults answer: the remote
/// config, a refresh (tokens fresh by the real clock), `GET /v1/me` with [me],
/// and 204 for the rest.
Future<AccountApp> pumpAccountApp(
  WidgetTester tester, {
  bool signedIn = false,
  Map<String, Object?>? me,
  ResponseBody? Function(RequestOptions request)? respond,
  Map<String, String> settings = const {},
  String? language,
  bool onboarded = true,
  SetAsideData? setAside,
  AppConfig? config,
  List<Override> overrides = const [],
  Size size = const Size(400, 900),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  // No device_info plugin in tests: the device name falls back to the
  // platform's, and answers at once (an unmocked channel would wait for
  // real time).
  const deviceInfo = MethodChannel('dev.fluttercommunity.plus/device_info');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    deviceInfo,
    (call) async => throw PlatformException(code: 'unavailable'),
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      deviceInfo,
      null,
    ),
  );
  final store = MapAuthSecretStore();
  if (signedIn) {
    store.values[AuthSession.sessionKey] = StoredSession(
      userId: testUserId,
      refreshToken: 'refresh-token-0',
      refreshTokenExpiresAt: DateTime.now().toUtc().add(
        const Duration(days: 365),
      ),
    ).encode();
  }
  final clipboard = CountingClipboard();
  final container = createTestContainer(
    settings: settings,
    language: language,
    onboarded: onboarded,
    authStore: store,
    setAside: setAside,
    config: config,
    overrides: [
      clipboardCleanerProvider.overrideWithValue(clipboard),
      ...overrides,
    ],
  );
  var refreshes = 0;
  final adapter = FakeHttpAdapter(
    (request) =>
        respond?.call(request) ??
        switch (request.path) {
          '/v1/config' => FakeHttpAdapter.json(remoteConfigJson()),
          '/v1/auth/refresh' => FakeHttpAdapter.json(
            tokenPairJson(n: ++refreshes, now: DateTime.now().toUtc()),
          ),
          '/v1/me' => FakeHttpAdapter.json(me ?? meJson()),
          _ => FakeHttpAdapter.empty(204),
        },
  );
  container.read(apiClientProvider).httpClientAdapter = adapter;
  // As the app's start does before the first frame (app_startup.dart).
  await container.read(authSessionProvider).load();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const KitaabApp()),
  );
  await tester.pumpAndSettle();
  return AccountApp._(container, adapter, store, clipboard);
}

/// The settings an earlier run cached for [me].
Map<String, String> cachedProfile(Map<String, Object?> me) => {
  SettingsKeys.accountProfile: jsonEncode(me),
};
