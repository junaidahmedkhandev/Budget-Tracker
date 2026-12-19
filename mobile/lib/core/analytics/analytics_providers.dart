import 'dart:async';

import 'package:kitaab/core/analytics/analytics.dart';
import 'package:kitaab/core/analytics/analytics_queue.dart';
import 'package:kitaab/core/analytics/posthog_transport.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/platform/os_version.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'analytics_providers.g.dart';

/// Builds the transport when analytics starts. Tests override it with a
/// fake, so no test ever sends a real event.
@Riverpod(keepAlive: true)
AnalyticsTransport Function(String projectKey) analyticsTransportFactory(
  Ref ref,
) {
  final version = ref.watch(appInfoProvider).version.toString();
  return (key) => PostHogTransport(projectKey: key, appVersion: version);
}

/// Reads PLAN §14.2's `os_major`. Tests override it.
@Riverpod(keepAlive: true)
Future<int?> Function() osMajorReader(Ref ref) => readOsMajor;

/// The analytics client. It does nothing until the user consents
/// ([Analytics.start]), and nothing at all without the build's project key.
@Riverpod(keepAlive: true)
Analytics analytics(Ref ref) {
  final key = ref.watch(appConfigProvider).posthogProjectKey;
  final makeTransport = ref.watch(analyticsTransportFactoryProvider);
  final analytics = Analytics(
    projectKey: key,
    appVersion: ref.watch(appInfoProvider).version.toString(),
    settings: ref.watch(localSettingsStoreProvider),
    queue: AnalyticsQueue(ref.watch(appDatabaseProvider)),
    transport: () => makeTransport(key!),
    context: () => (
      lang: ref.read(appLocaleProvider).languageCode,
      isGuest: ref.read(authStatusProvider) is! SignedIn,
    ),
    readOsMajor: ref.watch(osMajorReaderProvider),
  );
  ref
    ..listen(forcedUpdateProvider, (_, shown) {
      if (shown) {
        unawaited(analytics.forcedUpdateShown());
      }
    }, fireImmediately: true)
    ..onDispose(analytics.dispose);
  return analytics;
}
