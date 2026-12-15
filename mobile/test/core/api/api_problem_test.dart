import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/problem_text.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

DioException withResponse(
  Object? data, {
  int status = 400,
  Map<String, List<String>> headers = const {},
}) {
  final options = RequestOptions(path: '/v1/x');
  return DioException.badResponse(
    statusCode: status,
    requestOptions: options,
    response: Response<Object?>(
      requestOptions: options,
      statusCode: status,
      data: data,
      headers: Headers.fromMap(headers),
    ),
  );
}

/// Every code 2C's flows can meet (PLAN §10.5, §6.11).
const codes2C = [
  'network_unavailable',
  'rate_limited',
  'service_maintenance',
  'config_unavailable',
  'app_version_unsupported',
  'auth_invalid_credentials',
  'auth_token_missing',
  'auth_token_invalid',
  'auth_token_expired',
  'auth_refresh_invalid',
  'auth_refresh_reuse_detected',
  'auth_session_revoked',
  'auth_account_deactivated',
  'auth_social_token_invalid',
  'auth_reauth_required',
  'auth_email_not_verified',
  'auth_link_requires_verification',
  'auth_link_requires_sign_in',
  'auth_provider_conflict',
  'auth_last_sign_in_method',
  'auth_sign_in_conflict',
  'auth_provider_unavailable',
  'email_address_taken',
  'email_invalid',
  'email_unchanged',
  'password_too_short',
  'password_too_long',
  'password_common',
  'password_breached',
  'password_invalid',
  'token_invalid',
  'verify_requires_sign_in',
];

void main() {
  group('ApiProblem', () {
    test('reads a ProblemDetails body', () {
      final problem = ApiProblem.fromDio(
        withResponse(
          {
            'status': 400,
            'code': 'validation_failed',
            'errors': {
              'password': ['password_too_short', 7],
              'email': 'not a list',
            },
            'correlationId': '0HN8:00000001',
          },
          headers: {
            'retry-after': ['12'],
          },
        ),
      );

      expect(problem.code, 'validation_failed');
      expect(problem.status, 400);
      expect(problem.fieldErrors, {
        'password': ['password_too_short'],
      });
      expect(problem.fieldCode('password'), 'password_too_short');
      expect(problem.fieldCode('email'), isNull);
      expect(problem.retryAfter, const Duration(seconds: 12));
      expect(problem.correlationId, '0HN8:00000001');
      expect('$problem', 'ApiProblem(validation_failed)');
    });

    test('reads a body that arrived as text', () {
      final problem = ApiProblem.fromDio(
        withResponse('{"code":"auth_invalid_credentials"}', status: 401),
      );
      expect(problem.code, 'auth_invalid_credentials');
    });

    test('a response without a code gets one from its status', () {
      String codeOf(Object? data, int status) =>
          ApiProblem.fromDio(withResponse(data, status: status)).code;

      expect(codeOf(null, 429), 'rate_limited');
      expect(codeOf('', 426), 'app_version_unsupported');
      expect(codeOf('<html>', 502), 'internal_error');
      expect(codeOf([1], 404), ApiProblem.unexpectedResponse);
      expect(codeOf({'code': ''}, 400), ApiProblem.unexpectedResponse);
    });

    test('a bad Retry-After or correlation ID is ignored', () {
      final problem = ApiProblem.fromDio(
        withResponse(
          {'code': 'rate_limited', 'correlationId': ''},
          status: 429,
          headers: {
            'retry-after': ['soon'],
          },
        ),
      );
      expect(problem.retryAfter, isNull);
      expect(problem.correlationId, isNull);
    });

    test('no response is network_unavailable; a cancel is its own code', () {
      final options = RequestOptions(path: '/v1/x');
      expect(
        ApiProblem.fromDio(
          DioException.connectionTimeout(
            timeout: const Duration(seconds: 15),
            requestOptions: options,
          ),
        ).isNetwork,
        isTrue,
      );
      expect(
        ApiProblem.fromDio(
          DioException.requestCancelled(requestOptions: options, reason: null),
        ).code,
        ApiProblem.requestCancelled,
      );
    });

    test('a problem carried inside a Dio error is kept as it is', () {
      const inner = ApiProblem('auth_refresh_reuse_detected', status: 401);
      expect(
        ApiProblem.fromDio(
          DioException(requestOptions: RequestOptions(), error: inner),
        ),
        same(inner),
      );
    });
  });

  group('problemText', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final language = locale.languageCode;

      test('every 2C code has its own text in $language', () {
        final generic = l10n.errorGenericNoReference;
        for (final code in codes2C) {
          final text = codeText(l10n, code);
          expect(text, isNotNull, reason: code);
          expect(text, isNot(generic), reason: code);
          expect(text, isNot(contains('{')), reason: code);
        }
      });

      test('an unknown code shows the generic text with the reference '
          '($language)', () {
        expect(
          problemText(
            l10n,
            const ApiProblem('internal_error', correlationId: 'REF-42'),
          ),
          allOf(contains('REF-42'), l10n.errorGeneric('REF-42')),
        );
        expect(
          problemText(l10n, const ApiProblem('forbidden')),
          l10n.errorGenericNoReference,
        );
      });

      test('validation shows the first field text it knows ($language)', () {
        expect(
          problemText(
            l10n,
            const ApiProblem(
              'validation_failed',
              fieldErrors: {
                'device.platform': ['platform_invalid'],
                'password': ['password_too_short'],
              },
            ),
          ),
          l10n.errorPasswordTooShort(10),
        );
        expect(
          problemText(
            l10n,
            const ApiProblem(
              'validation_failed',
              fieldErrors: {
                'x': ['required'],
              },
            ),
          ),
          l10n.errorValidationFailed,
        );
        expect(
          problemText(l10n, const ApiProblem('auth_session_revoked')),
          l10n.errorAuthSessionEnded,
        );
      });
    }

    test('the texts use the labels the screens and the emails use', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final ur = lookupAppLocalizations(const Locale('ur'));
      // "Settings, then Account" and "Forgot password", as in the email
      // templates (Kitaab.Infrastructure/Email/Templates).
      const settingsAccountUr =
          'سیٹنگز، '
          'پھر اکاؤنٹ';
      const forgotPasswordUr =
          'پاس ورڈ '
          'بھول گئے';

      for (final text in [
        en.errorAuthLinkRequiresSignIn,
        en.errorVerifyRequiresSignIn,
      ]) {
        expect(text, contains('Settings, then Account'));
        expect(text, contains('Forgot password'));
      }
      for (final text in [
        ur.errorAuthLinkRequiresSignIn,
        ur.errorVerifyRequiresSignIn,
      ]) {
        expect(text, contains(settingsAccountUr));
        expect(text, contains(forgotPasswordUr));
      }
    });
  });
}
