// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Budget Tracker';

  @override
  String get navHome => 'Home';

  @override
  String get navTransactions => 'Transactions';

  @override
  String get navAdd => 'Add';

  @override
  String get navReports => 'Reports';

  @override
  String get navMore => 'More';

  @override
  String get addTransactionTitle => 'Add transaction';

  @override
  String get actionClose => 'Close';

  @override
  String get emptyNothingHereYet => 'Nothing here yet';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageUrdu => 'اردو';

  @override
  String get settingsCrashReports => 'Send crash reports';

  @override
  String get settingsCrashReportsDetail =>
      'Helps fix problems. Reports never include amounts, names or notes.';

  @override
  String get forcedUpdateTitle => 'Update required';

  @override
  String get forcedUpdateBody =>
      'This version is no longer supported. Update the app to keep using it. Your data stays on this phone.';

  @override
  String get forcedUpdateAction => 'Update';

  @override
  String get forcedUpdateStoreUnavailable =>
      'Couldn\'t open the store. Update the app from Google Play.';

  @override
  String get actionRetry => 'Try again';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get databaseErrorTitle => 'Your data can\'t be opened right now';

  @override
  String get databaseErrorBody =>
      'Your data is still on this phone. The phone\'s secure storage didn\'t unlock it, which sometimes happens after a system update. Try again, or restart the phone and open the app again.';

  @override
  String get databaseErrorBodyTemporary =>
      'Your data is still on this phone, but the phone couldn\'t open it just now. This can happen when the phone is busy. Try again, or restart the phone and open the app again.';

  @override
  String get databaseErrorBodyDiskFull =>
      'Your data is still on this phone, but the phone\'s storage is full, so the app can\'t open it. Free up some space, then try again.';

  @override
  String get databaseErrorBodyUnexpected =>
      'Your data is still on this phone, but something went wrong while opening it. Update the app from the Play Store, then try again.';

  @override
  String get databaseErrorBodyDamaged =>
      'Your data is still on this phone, but its file looks damaged, so the app can\'t open it. You can try again, or set it aside and start fresh. The damaged file is kept, not deleted.';

  @override
  String get appStartErrorTitle => 'The app couldn\'t start';

  @override
  String get appStartErrorBody =>
      'Something went wrong while the app was starting. Your data hasn\'t changed. Try again, or restart the phone and open the app again.';

  @override
  String get appStartErrorRetryFailed => 'It still couldn\'t start.';

  @override
  String get databaseErrorRetryFailed => 'Still can\'t open it.';

  @override
  String get databaseErrorStartFresh => 'Start fresh';

  @override
  String get databaseStartFreshTitle => 'Set your data aside and start fresh?';

  @override
  String get databaseStartFreshBody =>
      'The app will start empty, and you won\'t see your current data in it. That data stays on this phone, set aside and not deleted. Uninstalling the app or clearing its storage deletes it.';

  @override
  String get databaseStartFreshConfirm => 'Set aside and start fresh';

  @override
  String get amountHidden => 'Amount hidden';

  @override
  String get keypadDelete => 'Delete';

  @override
  String get keypadDecimal => 'Decimal point';

  @override
  String get keypadPlus => 'Plus';

  @override
  String get keypadMinus => 'Minus';

  @override
  String get keypadTimes => 'Times';

  @override
  String get keypadDivide => 'Divide';

  @override
  String get badgePending => 'Pending';

  @override
  String get badgeAttachment => 'Has a receipt';

  @override
  String get budgetOver => 'Over budget';

  @override
  String get budgetPace => 'Expected by today';

  @override
  String get stateLoading => 'Loading';

  @override
  String get stateErrorRetry => 'Try again';

  @override
  String get syncSynced => 'Synced';

  @override
  String get syncSyncing => 'Syncing';

  @override
  String get syncOffline => 'Offline';

  @override
  String get syncError => 'Sync problem';

  @override
  String syncPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes waiting',
      one: '1 change waiting',
    );
    return '$_temp0';
  }

  @override
  String errorGeneric(String reference) {
    return 'Something went wrong. Please try again. If it keeps happening, contact support with this reference: $reference';
  }

  @override
  String get errorGenericNoReference =>
      'Something went wrong. Please try again.';

  @override
  String get errorNetworkUnavailable =>
      'You\'re offline, or the server can\'t be reached. Check your connection and try again.';

  @override
  String get errorRateLimited =>
      'Too many tries. Please wait a little and try again.';

  @override
  String get errorServiceUnavailable =>
      'The service isn\'t available right now. Please try again later.';

  @override
  String get errorAppVersionUnsupported =>
      'This version of the app is no longer supported. Please update it.';

  @override
  String get errorValidationFailed =>
      'Some details aren\'t right. Check them and try again.';

  @override
  String get errorAuthInvalidCredentials =>
      'That email or password isn\'t right.';

  @override
  String get errorAuthSessionEnded =>
      'Your session ended. Please sign in again.';

  @override
  String get errorAuthAccountDeactivated => 'This account was deleted.';

  @override
  String get errorAuthSocialTokenInvalid =>
      'Google sign-in didn\'t work. Please try again.';

  @override
  String get errorAuthReauthRequired => 'Please confirm it\'s you again.';

  @override
  String get errorAuthEmailNotVerified =>
      'Confirm your email address first, using the link we sent you.';

  @override
  String get errorAuthLinkRequiresVerification =>
      'Check your email: confirm your password with the link we sent, then add Google.';

  @override
  String get errorAuthLinkRequiresSignIn =>
      'To use Google with this email, sign in another way first, then add Google in Settings, then Account. If you can\'t sign in, use Forgot password.';

  @override
  String get errorAuthProviderConflict =>
      'This email\'s account is linked to a different Google account.';

  @override
  String get errorAuthLastSignInMethod =>
      'Add a password first, so you can still sign in.';

  @override
  String get errorAuthSignInConflict =>
      'Another sign-in was happening at the same time. Please try again.';

  @override
  String get errorAuthProviderUnavailable =>
      'Google sign-in isn\'t available right now. Please try again later.';

  @override
  String get errorEmailAddressTaken =>
      'Another account already uses this email address.';

  @override
  String get errorEmailInvalid => 'Enter a valid email address.';

  @override
  String get errorEmailUnchanged => 'That\'s already your email address.';

  @override
  String errorPasswordTooShort(int min) {
    return 'Use at least $min characters.';
  }

  @override
  String errorPasswordTooLong(int max) {
    return 'Use at most $max characters.';
  }

  @override
  String get errorPasswordCommon =>
      'This password is too common. Choose another one.';

  @override
  String get errorPasswordBreached =>
      'This password has appeared in a data breach. Choose another one.';

  @override
  String get errorPasswordInvalid =>
      'This password has characters that can\'t be used.';

  @override
  String get errorTokenInvalid =>
      'This link has expired or was already used. Ask for a new one.';

  @override
  String get errorVerifyRequiresSignIn =>
      'Open this link in the app while signed in to that account. Or use Forgot password: it confirms the address but removes the Google sign-in that wasn\'t confirmed; you can add Google again in Settings, then Account.';
}
