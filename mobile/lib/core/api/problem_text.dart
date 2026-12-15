import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/password_rule.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';

/// The message for a failed call (PLAN §10.5): each `code` has its own
/// `error*` text; a `validation_failed` shows its first field's text; any
/// other code shows the generic text with the correlation ID.
String problemText(AppLocalizations l10n, ApiProblem problem) {
  if (problem.code == 'validation_failed') {
    for (final codes in problem.fieldErrors.values) {
      for (final code in codes) {
        if (codeText(l10n, code) case final text?) {
          return text;
        }
      }
    }
    return l10n.errorValidationFailed;
  }
  if (codeText(l10n, problem.code) case final text?) {
    return text;
  }
  final reference = problem.correlationId;
  return reference == null
      ? l10n.errorGenericNoReference
      : l10n.errorGeneric(reference);
}

/// The text of one problem or field [code], or null when it has none of its
/// own (a bug, or a code the app doesn't know yet).
String? codeText(AppLocalizations l10n, String code) => switch (code) {
  ApiProblem.networkUnavailable => l10n.errorNetworkUnavailable,
  'rate_limited' => l10n.errorRateLimited,
  'service_maintenance' || 'config_unavailable' => l10n.errorServiceUnavailable,
  'app_version_unsupported' => l10n.errorAppVersionUnsupported,
  'auth_invalid_credentials' => l10n.errorAuthInvalidCredentials,
  'auth_token_missing' ||
  'auth_token_invalid' ||
  'auth_token_expired' ||
  'auth_refresh_invalid' ||
  'auth_refresh_reuse_detected' ||
  'auth_session_revoked' => l10n.errorAuthSessionEnded,
  'auth_account_deactivated' => l10n.errorAuthAccountDeactivated,
  'auth_social_token_invalid' => l10n.errorAuthSocialTokenInvalid,
  'auth_reauth_required' => l10n.errorAuthReauthRequired,
  'auth_email_not_verified' => l10n.errorAuthEmailNotVerified,
  'auth_link_requires_verification' => l10n.errorAuthLinkRequiresVerification,
  'auth_link_requires_sign_in' => l10n.errorAuthLinkRequiresSignIn,
  'auth_provider_conflict' => l10n.errorAuthProviderConflict,
  'auth_last_sign_in_method' => l10n.errorAuthLastSignInMethod,
  'auth_sign_in_conflict' => l10n.errorAuthSignInConflict,
  'auth_provider_unavailable' ||
  ApiProblem.googleUnavailable => l10n.errorAuthProviderUnavailable,
  ApiProblem.googleFailed => l10n.errorGoogleFailed,
  'email_address_taken' => l10n.errorEmailAddressTaken,
  'email_invalid' => l10n.errorEmailInvalid,
  'email_unchanged' => l10n.errorEmailUnchanged,
  PasswordRule.tooShort => l10n.errorPasswordTooShort(PasswordRule.minLength),
  PasswordRule.tooLong => l10n.errorPasswordTooLong(PasswordRule.maxLength),
  'password_common' => l10n.errorPasswordCommon,
  'password_breached' => l10n.errorPasswordBreached,
  PasswordRule.invalid => l10n.errorPasswordInvalid,
  'token_invalid' => l10n.errorTokenInvalid,
  'verify_requires_sign_in' => l10n.errorVerifyRequiresSignIn,
  _ => null,
};
