import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_version.dart';

void main() {
  group('AppConfig.parse', () {
    AppConfig parse(Map<String, String> defines, {String? nativeFlavor}) =>
        AppConfig.parse(nativeFlavor: nativeFlavor, defines: defines);

    test('reads the dev config with the emulator host over http', () {
      final config = parse({
        'FLAVOR': 'dev',
        'API_BASE_URL': 'http://10.0.2.2:8080',
      }, nativeFlavor: 'dev');
      expect(config.flavor, Flavor.dev);
      expect(config.apiBaseUrl, Uri.parse('http://10.0.2.2:8080'));
      expect(config.sentryDsn, isNull);
    });

    test('the committed dev config uses localhost (the phone over adb '
        'reverse) and the dev web client ID (2C stop B); staging and prod '
        'leave Google sign-in off', () {
      final file = File('config/dev.json').readAsStringSync();
      final defines = (jsonDecode(file) as Map<String, Object?>).map(
        (key, value) => MapEntry(key, '$value'),
      );
      final config = parse(defines, nativeFlavor: 'dev');

      expect(config.apiBaseUrl, Uri.parse('http://localhost:8080'));
      expect(
        config.googleServerClientId,
        matches(RegExp(r'^[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com$')),
      );
      for (final flavor in ['staging', 'prod']) {
        final other = File('config/$flavor.json').readAsStringSync();
        expect(
          jsonDecode(other),
          containsPair('GOOGLE_SERVER_CLIENT_ID', ''),
          reason: flavor,
        );
      }
    });

    test('keeps a Google web client ID, and refuses anything else', () {
      final config = parse({
        'FLAVOR': 'dev',
        'API_BASE_URL': 'http://localhost:8080',
        'GOOGLE_SERVER_CLIENT_ID': ' 123-abc.apps.googleusercontent.com ',
      });
      expect(config.googleServerClientId, '123-abc.apps.googleusercontent.com');
      expect(
        config,
        isNot(
          parse({'FLAVOR': 'dev', 'API_BASE_URL': 'http://localhost:8080'}),
        ),
      );
      expect(
        () => parse({
          'FLAVOR': 'dev',
          'API_BASE_URL': 'http://localhost:8080',
          'GOOGLE_SERVER_CLIENT_ID': 'GOCSPX-a-client-secret',
        }),
        throwsA(isA<AppConfigError>()),
      );
    });

    test('keeps a Sentry DSN when one is passed', () {
      final config = parse({
        'FLAVOR': 'staging',
        'API_BASE_URL': 'https://api.staging.example.org',
        'SENTRY_DSN': 'https://key@o1.ingest.de.sentry.io/1',
      });
      expect(config.sentryDsn, 'https://key@o1.ingest.de.sentry.io/1');
    });

    test('rejects a missing or unknown flavor', () {
      expect(() => parse({}), throwsA(isA<AppConfigError>()));
      expect(
        () => parse({'FLAVOR': 'qa', 'API_BASE_URL': 'https://a.example'}),
        throwsA(isA<AppConfigError>()),
      );
    });

    test('rejects defines for a different flavor than the build', () {
      expect(
        () => parse({
          'FLAVOR': 'dev',
          'API_BASE_URL': 'http://10.0.2.2:8080',
        }, nativeFlavor: 'prod'),
        throwsA(
          isA<AppConfigError>().having(
            (e) => e.toString(),
            'message',
            contains('config/prod.json'),
          ),
        ),
      );
    });

    test('rejects an empty API URL (staging and prod before the domain)', () {
      expect(
        () => parse({'FLAVOR': 'prod', 'API_BASE_URL': ''}),
        throwsA(isA<AppConfigError>()),
      );
    });

    test('allows plain http only in dev, and only to local hosts', () {
      expect(
        () => parse({'FLAVOR': 'prod', 'API_BASE_URL': 'http://api.example'}),
        throwsA(isA<AppConfigError>()),
      );
      expect(
        () => parse({'FLAVOR': 'dev', 'API_BASE_URL': 'http://192.168.1.5'}),
        throwsA(isA<AppConfigError>()),
      );
      expect(
        parse({'FLAVOR': 'dev', 'API_BASE_URL': 'http://localhost:8080'})
            .apiBaseUrl
            .host,
        'localhost',
      );
    });

    test('is a value', () {
      final a = parse({'FLAVOR': 'dev', 'API_BASE_URL': 'http://localhost'});
      final b = parse({'FLAVOR': 'dev', 'API_BASE_URL': 'http://localhost'});
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  group('AppVersion', () {
    test('parses MAJOR.MINOR.PATCH and orders numerically', () {
      expect(
        AppVersion.parse('1.10.0').compareTo(AppVersion.parse('1.9.9')),
        1,
      );
      expect(AppVersion.parse('0.1.0') < AppVersion.parse('1.0.0'), isTrue);
      expect(AppVersion.parse('2.0.0') < AppVersion.parse('2.0.0'), isFalse);
      expect(AppVersion.parse('1.2.3'), const AppVersion(1, 2, 3));
      expect(
        AppVersion.parse('1.2.3').hashCode,
        const AppVersion(1, 2, 3).hashCode,
      );
      expect(AppVersion.parse('1.2.3').toString(), '1.2.3');
    });

    test('rejects anything else, like the server does', () {
      for (final text in [
        '',
        '1.2',
        '1.2.3.4',
        '1.2.x',
        '-1.2.3',
        '1.2.1234567',
      ]) {
        expect(AppVersion.tryParse(text), isNull, reason: text);
      }
      expect(() => AppVersion.parse('1.2'), throwsFormatException);
    });
  });
}
