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

  Future<void> capture(Object error, StackTrace? stackTrace);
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
    await SentryFlutter.init((options) {
      options
        ..dsn = _config.sentryDsn
        ..environment = _config.flavor.name
        ..sendDefaultPii = false
        ..attachScreenshot = false
        ..attachViewHierarchy = false
        ..enableAutoPerformanceTracing = false
        ..maxBreadcrumbs = 30
        ..beforeSend = scrubEvent
        ..beforeBreadcrumb = scrubBreadcrumb;
    });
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
  Future<void> capture(Object error, StackTrace? stackTrace) async {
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
  Future<void> start() async {
    if (state) {
      await ref.read(crashBackendProvider).start();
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
  }

  /// Reports an error the app caught but didn't expect.
  Future<void> record(Object error, StackTrace? stackTrace) =>
      ref.read(crashBackendProvider).capture(error, stackTrace);
}
