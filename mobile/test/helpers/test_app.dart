import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';

import 'fake_set_aside_data.dart';
import 'map_auth_secret_store.dart';

/// The app version tests run as.
const testAppVersion = AppVersion(1, 4, 0);

const testAppInfo = AppInfo(
  version: testAppVersion,
  packageName: 'com.example.kitaab.dev',
);

/// The local owner ID of the install tests run as (`LocalData.prepare` makes
/// a random one).
const testLocalOwnerId = 'd3c1f0a2-5b7e-4c9d-8a6f-2e4b1c7d9f30';

final testAppConfig = AppConfig(
  flavor: Flavor.dev,
  apiBaseUrl: Uri.parse('http://10.0.2.2:8080'),
);

/// A container like the one `main` builds, on an in-memory database, as if
/// startup had read [settings] (with [testLocalOwnerId]) and, when
/// [language] is given, a settings row with that language. Onboarding is
/// finished unless [onboarded] is false. The set-aside data is [setAside], or
/// none.
ProviderContainer createTestContainer({
  AppDatabase? database,
  Map<String, String> settings = const {},
  String? language,
  bool onboarded = true,
  AppConfig? config,
  AppInfo appInfo = testAppInfo,
  AuthSecretStore? authStore,
  SetAsideData? setAside,
  List<Override> overrides = const [],
}) {
  final db = database ?? AppDatabase(NativeDatabase.memory());
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      initialSettingsProvider.overrideWithValue({
        SettingsKeys.localOwnerId: testLocalOwnerId,
        if (onboarded)
          SettingsKeys.onboardingCompletedAt: '2026-12-01T09:00:00.000Z',
        ...settings,
      }),
      initialUserSettingsProvider.overrideWithValue(
        language == null
            ? null
            : UserSettings.defaults(testLocalOwnerId)
                  .copyWith(language: language),
      ),
      appInfoProvider.overrideWithValue(appInfo),
      appConfigProvider.overrideWithValue(config ?? testAppConfig),
      authSecretStoreProvider.overrideWithValue(
        authStore ?? MapAuthSecretStore(),
      ),
      setAsideDataProvider.overrideWithValue(setAside ?? FakeSetAsideData()),
      ...overrides,
    ],
  );
  addTearDown(() async {
    container.dispose();
    if (database == null) {
      await db.close();
    }
  });
  return container;
}

/// Pumps the app with [createTestContainer].
Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  AppDatabase? database,
  Map<String, String> settings = const {},
  String? language,
  bool onboarded = true,
  AppConfig? config,
  List<Override> overrides = const [],
}) async {
  final container = createTestContainer(
    database: database,
    settings: settings,
    language: language,
    onboarded: onboarded,
    config: config,
    overrides: overrides,
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const KitaabApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

/// A remote config body as the server sends it.
Map<String, Object?> remoteConfigJson({
  String minSupportedVersion = '1.0.0',
  String latestVersion = '1.4.0',
  List<Map<String, Object?>> notices = const [],
  Map<String, Object?> maintenance = const {'active': false, 'message': null},
}) => {
  'minSupportedVersion': minSupportedVersion,
  'latestVersion': latestVersion,
  'flags': <String, Object?>{},
  'killSwitches': <String, Object?>{},
  'notices': notices,
  'maintenance': maintenance,
};

/// A remote config notice (PLAN §10.3), in both languages.
Map<String, Object?> noticeJson(
  String id, {
  String severity = 'info',
  String title = 'Notice',
  String body = 'Something to know.',
  String? urTitle,
  String? urBody,
}) => {
  'id': id,
  'severity': severity,
  'title': {'en': title, 'ur': urTitle ?? title},
  'body': {'en': body, 'ur': urBody ?? body},
};

/// The stored form of a cached remote config (`config.remote_cache`).
String cachedConfigSetting({
  String minSupportedVersion = '1.0.0',
  String etag = '"v1"',
  List<Map<String, Object?>> notices = const [],
  Map<String, Object?> maintenance = const {'active': false, 'message': null},
}) => jsonEncode({
  'etag': etag,
  'config': remoteConfigJson(
    minSupportedVersion: minSupportedVersion,
    notices: notices,
    maintenance: maintenance,
  ),
});

/// Answers Dio requests from a function and records them.
class FakeHttpAdapter implements HttpClientAdapter {
  new(this.respond);

  final ResponseBody Function(RequestOptions request) respond;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}

  /// A JSON response.
  static ResponseBody json(
    Object? body, {
    int status = 200,
    Map<String, List<String>> headers = const {},
  }) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );

  /// An empty response with [status].
  static ResponseBody empty(int status) => ResponseBody.fromString('', status);
}
