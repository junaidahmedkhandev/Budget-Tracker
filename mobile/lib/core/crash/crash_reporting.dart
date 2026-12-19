import 'package:kitaab/core/analytics/analytics_providers.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/crash/crash_scrubbing.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

part 'crash_reporting.g.dart';

/// Where crash reports go. The app uses Sentry (ADR-0003); tests use a fake.
abstract interface class CrashBackend {
  /// False when the build has no Sentry DSN: nothing is ever sent.
  bool get available;

  bool get running;

  Future<void> start();

  Future<void> stop();

  Future<void> report(Object error, StackTrace? stackTrace);
}

/// The Sentry options (ADR-0003). Dart events and breadcrumbs are scrubbed by
/// [scrubEvent] and [scrubBreadcrumb]. Native Android crashes and ANRs are
/// sent by the Android SDK and never pass through them, so they rely on what
/// the native side is given:
/// - `sendDefaultPii` off (copied to the Android options by sentry_flutter);
/// - no user on the scope: the app never calls `Sentry.configureScope` with a
///   user, and the scope synced to native carries only scrubbed breadcrumbs;
/// - no screenshots or view hierarchy (both default to off on Android too);
/// - no native automatic breadcrumbs (activity, system events, taps), which
///   would bypass [scrubBreadcrumb];
/// - no tombstones, no thread dumps on events, no tracing, no replay.
void configureSentry(SentryFlutterOptions options, AppConfig config) {
  options
    ..dsn = config.sentryDsn
    ..environment = config.flavor.name
    ..sendDefaultPii = false
    ..attachScreenshot = false
    ..attachViewHierarchy = false
    ..enableAutoNativeBreadcrumbs = false
    ..enableTombstone = false
    ..attachThreads = false
    ..enableAutoPerformanceTracing = false
    ..tracesSampleRate = null
    ..maxBreadcrumbs = 30
    ..beforeSend = scrubEvent
    ..beforeBreadcrumb = scrubBreadcrumb;
  options.replay
    ..sessionSampleRate = null
    ..onErrorSampleRate = null;
}

/// Sentry, EU region (the DSN decides), with everything personal scrubbed
/// before sending. Only crashes and errors: no performance tracing, no
/// screenshots, no view hierarchy, no session replay.
class SentryCrashBackend implements CrashBackend {
  new(this._config);

  final AppConfig _config;
  var _running = false;

  @override
  bool get available => _config.sentryDsn != null;

  @override
  bool get running => _running;

  @override
  Future<void> start() async {
    if (!available || _running) {
      return;
    }
    await SentryFlutter.init((options) => configureSentry(options, _config));
    _running = true;
  }

  @override
  Future<void> stop() async {
    if (!_running) {
      return;
    }
    await Sentry.close();
    _running = false;
  }

  @override
  Future<void> report(Object error, StackTrace? stackTrace) async {
    if (_running) {
      await Sentry.captureException(error, stackTrace: stackTrace);
    }
  }
}

@Riverpod(keepAlive: true)
CrashBackend crashBackend(Ref ref) =>
    SentryCrashBackend(ref.watch(appConfigProvider));

/// Crash reporting: on by default, can be turned off (ADR-0003). The choice
/// is a device-local setting (PLAN §8).
@Riverpod(keepAlive: true)
class CrashReporting extends _$CrashReporting {
  @override
  bool build() =>
      ref.read(initialSettingsProvider)[SettingsKeys.crashReporting] != 'false';

  /// Starts reporting if it is on (after the first frame, PLAN §3.4 step 1).
  /// When it is off, also stops a backend that was started before the
  /// setting could be read (the data error screen reports with the default).
  Future<void> start() async {
    final backend = ref.read(crashBackendProvider);
    if (state) {
      await backend.start();
    } else {
      await backend.stop();
    }
  }

  Future<void> setEnabled({required bool enabled}) async {
    state = enabled;
    await ref
        .read(localSettingsStoreProvider)
        .write(SettingsKeys.crashReporting, '$enabled');
    final backend = ref.read(crashBackendProvider);
    if (enabled) {
      await backend.start();
    } else {
      await backend.stop();
    }
    // PLAN §14.3's `settings_changed` (sent only with analytics consent).
    await ref.read(analyticsProvider).crashReportingChanged(enabled: enabled);
  }

  /// Reports an error the app caught but didn't expect.
  Future<void> record(Object error, StackTrace? stackTrace) =>
      ref.read(crashBackendProvider).report(error, stackTrace);
}
