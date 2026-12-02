import 'package:flutter/services.dart' show appFlavor;
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_config.g.dart';

/// The build flavor (PLAN §16.1). Each has its own app ID, name and API.
enum Flavor { dev, staging, prod }

/// A missing or inconsistent build configuration. The app can't start with
/// one, so this is an [Error], not an exception to handle.
final class AppConfigError extends Error {
  new(this.message);

  final String message;

  @override
  String toString() => 'AppConfigError: $message';
}

/// Build configuration from `--dart-define-from-file=config/<flavor>.json`
/// (see config/README.md). Non-secret values only; the Sentry DSN comes from
/// a separate `--dart-define` and is optional.
@immutable
final class AppConfig {
  const new({required this.flavor, required this.apiBaseUrl, this.sentryDsn});

  /// Reads the compile-time defines and checks them against the native
  /// flavor (`--flavor`), so a dev config can never ship in a prod build.
  factory fromEnvironment() => AppConfig.parse(
    nativeFlavor: appFlavor,
    defines: const {
      'FLAVOR': String.fromEnvironment('FLAVOR'),
      'API_BASE_URL': String.fromEnvironment('API_BASE_URL'),
      'SENTRY_DSN': String.fromEnvironment('SENTRY_DSN'),
    },
  );

  /// Validates raw values; throws [AppConfigError] with a fix-it message.
  factory parse({
    required String? nativeFlavor,
    required Map<String, String> defines,
  }) {
    final name = defines['FLAVOR'] ?? '';
    final flavor = Flavor.values.where((f) => f.name == name).firstOrNull;
    if (flavor == null) {
      throw AppConfigError(
        'FLAVOR is "$name". Run with --flavor <flavor> '
        '--dart-define-from-file=config/<flavor>.json.',
      );
    }
    if (nativeFlavor != null && nativeFlavor != name) {
      throw AppConfigError(
        'The build is --flavor $nativeFlavor but the defines are for $name. '
        'Use config/$nativeFlavor.json.',
      );
    }

    final url = Uri.tryParse(defines['API_BASE_URL'] ?? '');
    if (url == null || url.host.isEmpty || !url.hasScheme) {
      throw AppConfigError(
        'API_BASE_URL is not set for $name (config/$name.json).',
      );
    }
    if (url.scheme != 'https' &&
        !(flavor == Flavor.dev &&
            url.scheme == 'http' &&
            _cleartextHosts.contains(url.host))) {
      throw AppConfigError(
        'API_BASE_URL must use https. Plain http is allowed only in dev, to '
        '${_cleartextHosts.join(', ')}.',
      );
    }

    final dsn = defines['SENTRY_DSN'] ?? '';
    return AppConfig(
      flavor: flavor,
      apiBaseUrl: url,
      sentryDsn: dsn.isEmpty ? null : dsn,
    );
  }

  /// The only hosts the dev build's network security config allows over
  /// plain http (android/app/src/dev/res/xml/network_security_config.xml).
  static const _cleartextHosts = ['10.0.2.2', 'localhost', '127.0.0.1'];

  final Flavor flavor;
  final Uri apiBaseUrl;

  /// Null when crash reporting isn't configured for this build.
  final String? sentryDsn;

  @override
  bool operator ==(Object other) =>
      other is AppConfig &&
      other.flavor == flavor &&
      other.apiBaseUrl == apiBaseUrl &&
      other.sentryDsn == sentryDsn;

  @override
  int get hashCode => Object.hash(flavor, apiBaseUrl, sentryDsn);
}

/// The build configuration. Tests override it.
@Riverpod(keepAlive: true)
AppConfig appConfig(Ref ref) => AppConfig.fromEnvironment();
