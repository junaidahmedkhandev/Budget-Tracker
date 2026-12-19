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
      'Your data is still on this phone, but something went wrong while opening it. Update the app from Google Play, then try again.';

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
      'Check your email: choose your password with the link we sent (it lasts 1 hour), then try Google again.';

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

  @override
  String get actionSignIn => 'Sign in';

  @override
  String get actionCreateAccount => 'Create account';

  @override
  String get actionForgotPassword => 'Forgot password';

  @override
  String get actionSignOut => 'Sign out';

  @override
  String get actionContinue => 'Continue';

  @override
  String get actionSend => 'Send';

  @override
  String get actionSendAgain => 'Send again';

  @override
  String get actionSendLinkAgain => 'Send the link again';

  @override
  String get actionHaveLink => 'I have the link';

  @override
  String get actionBackToSignIn => 'Back to sign in';

  @override
  String get actionPasteLink => 'Paste the link';

  @override
  String get actionPaste => 'Paste';

  @override
  String get actionOpenLink => 'Open the link';

  @override
  String get actionShowPassword => 'Show password';

  @override
  String get actionHidePassword => 'Hide password';

  @override
  String get actionSavePassword => 'Save password';

  @override
  String get actionKeepOldEmail => 'Keep my old email';

  @override
  String get actionSignOutOthers => 'Sign out all other devices';

  @override
  String actionRetryIn(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Try again in $seconds seconds',
      one: 'Try again in 1 second',
    );
    return '$_temp0';
  }

  @override
  String actionRetryInMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Try again in $minutes minutes',
      one: 'Try again in 1 minute',
    );
    return '$_temp0';
  }

  @override
  String get fieldEmail => 'Email';

  @override
  String get fieldPassword => 'Password';

  @override
  String get fieldNewPassword => 'New password';

  @override
  String get fieldLink => 'Link from the email';

  @override
  String get errorFieldRequired => 'Fill this in.';

  @override
  String passwordRuleHelper(int min, int max, int count) {
    return '$min to $max characters. You have $count.';
  }

  @override
  String get createAccountIntro =>
      'Use an email address you can open: we send it a link to confirm it\'s yours.';

  @override
  String get createAccountHaveOne => 'I already have an account';

  @override
  String get forgotPasswordBody =>
      'Enter the email address of your account. If there\'s an account for it, we\'ll email the next steps there.';

  @override
  String get checkEmailTitle => 'Check your email';

  @override
  String checkEmailBody(String email) {
    return 'Look for an email from us at $email. If one arrives, open it and follow its steps. The email says how long its link works.';
  }

  @override
  String get checkEmailNothing =>
      'Nothing after a few minutes? Check your spam folder and that the address is right, then send again.';

  @override
  String get checkEmailSentAgain =>
      'Asked again. If an email is sent, it arrives in a few minutes.';

  @override
  String get verifyBannerTitle => 'Confirm your email address';

  @override
  String verifyBannerBody(String email) {
    return 'We sent a link to $email. Until you confirm it, anyone who can open that inbox could reset your password and take over this account.';
  }

  @override
  String get verifyLinkSent =>
      'If the address still needs confirming, a new link is on its way.';

  @override
  String get pasteLinkBody =>
      'Copy the whole link from our email, then paste it here.';

  @override
  String get pasteLinkEmpty =>
      'There\'s nothing to paste. Copy the link first.';

  @override
  String get pasteLinkInvalid =>
      'That isn\'t a link from our emails. Copy the whole link and try again.';

  @override
  String get linkIncomplete =>
      'This link isn\'t complete. Copy the whole link from the email and paste it.';

  @override
  String get linkWorking => 'One moment…';

  @override
  String get linkVerifyTitle => 'Confirm your email';

  @override
  String get linkVerifyDone => 'Your email address is confirmed.';

  @override
  String get linkResetTitle => 'Choose a new password';

  @override
  String get linkResetBody =>
      'Choose a new password for your account. Every device signed in to it will be signed out.';

  @override
  String get linkResetDone =>
      'Your password is changed, and every device was signed out. Sign in with your new password.';

  @override
  String get linkConfirmEmailTitle => 'Confirm your new email';

  @override
  String get linkConfirmEmailDone =>
      'Your new email address is confirmed. Use it to sign in from now on.';

  @override
  String get linkRevertTitle => 'Keep your old email';

  @override
  String get linkRevertBody =>
      'Your account\'s email address was changed. If that wasn\'t you, keep your old address: this removes the account\'s password and Google sign-in and signs out every device. We then send your old address a link to choose a new password.';

  @override
  String get linkRevertDone =>
      'Your old address is back, and every device was signed out. Check that inbox for a link to choose a new password; it lasts 1 hour.';

  @override
  String get linkRestoreTitle => 'Keep your account';

  @override
  String get linkRestoreBody =>
      'Your account is set to be deleted. To keep it, choose a new password; that cancels the deletion.';

  @override
  String get linkRestoreDone =>
      'Your account is kept. Sign in with your new password.';

  @override
  String get linkVerifyRefused =>
      'This link has expired or was already used. If your email address isn\'t confirmed yet, sign in and ask for a new link in Settings, then Account.';

  @override
  String get linkVerifyRefusedResend =>
      'This link has expired or was already used. Send the link again to ask for a new one.';

  @override
  String get linkResetRefused =>
      'This link has expired or was already used. Use Forgot password to ask for a new one.';

  @override
  String get linkConfirmEmailRefused =>
      'This link has expired or was already used. If your email address hasn\'t changed, start again from Settings, then Account.';

  @override
  String get linkRevertRefused =>
      'This link has expired or was already used, so it can\'t bring your old address back. If you already used it, check your old inbox for a link to choose a new password.';

  @override
  String get linkRestoreRefused =>
      'This link has expired or was already used. If you already kept your account, sign in. If not, use Forgot password to ask for the link again.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAccount => 'Account';

  @override
  String get accountNotSignedIn => 'Not signed in';

  @override
  String get accountSignedOutBody => 'You\'re not signed in on this phone.';

  @override
  String get accountEmailConfirmed => 'Confirmed';

  @override
  String get accountEmailNotConfirmed => 'Not confirmed yet';

  @override
  String get accountPasteLinkDetail =>
      'For a link in our emails that didn\'t open in the app';

  @override
  String get accountSignInMethods => 'Sign-in methods';

  @override
  String get accountPasswordSet => 'Set';

  @override
  String get accountPasswordNotSet => 'Not set';

  @override
  String get accountGoogle => 'Google';

  @override
  String get accountGoogleAdded => 'Added';

  @override
  String get accountGoogleNotAdded => 'Not added';

  @override
  String get accountDevices => 'Devices';

  @override
  String get sessionsTitle => 'Sessions';

  @override
  String get sessionsDetail => 'The devices signed in to this account';

  @override
  String get sessionThisDevice => 'This device';

  @override
  String sessionDetails(String platform, String version, String lastSeen) {
    return '$platform · version $version · last active $lastSeen';
  }

  @override
  String sessionSignOutDevice(String device) {
    return 'Sign out $device';
  }

  @override
  String sessionSignOutDeviceTitle(String device) {
    return 'Sign out $device?';
  }

  @override
  String get signOutOthersTitle => 'Sign out all other devices?';

  @override
  String get signOutDeviceBody =>
      'To use this account there again, sign in on that device.';

  @override
  String get signOutConfirmTitle => 'Sign out of this phone?';

  @override
  String get signOutConfirmBody =>
      'To use your account here again, you\'ll need to sign in.';

  @override
  String get signedOut => 'Signed out';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionDone => 'Done';

  @override
  String get actionDeleteAccount => 'Delete my account';

  @override
  String get actionWhatNow => 'What now?';

  @override
  String get fieldNewEmail => 'New email';

  @override
  String get accountChangeEmail => 'Change email';

  @override
  String get accountChangePassword => 'Change password';

  @override
  String get accountAddPassword => 'Add a password';

  @override
  String get accountDelete => 'Delete account';

  @override
  String accountGoogleUnproven(String google) {
    return 'Google sign-in for $google isn\'t confirmed through this account\'s email, so changing or resetting your password will remove it. You can add it again afterwards.';
  }

  @override
  String get reauthTitle => 'Confirm it\'s you';

  @override
  String get reauthBody => 'For your safety, enter your password to continue.';

  @override
  String get reauthWrongPassword => 'That password isn\'t right.';

  @override
  String get changePasswordBody =>
      'Choose a new password. Every other device signed in to your account will be signed out.';

  @override
  String get addPasswordBody =>
      'Add a password, so you can also sign in with your email. Every other device signed in to your account will be signed out.';

  @override
  String changePasswordGoogleWarning(String google) {
    return 'This also removes Google sign-in for $google, because it isn\'t confirmed through this account\'s email. You can add it again afterwards in Settings, then Account.';
  }

  @override
  String get passwordChangedDone =>
      'Your password was changed. Every other device was signed out.';

  @override
  String get passwordAddedDone =>
      'Your password was added. Every other device was signed out.';

  @override
  String passwordGoogleRemoved(String google) {
    return 'Google sign-in for $google was removed. You can add it again in Settings, then Account.';
  }

  @override
  String get changeEmailBody =>
      'Enter the new address. Your email stays the same until the change is confirmed from the new address.';

  @override
  String changeEmailSent(String newEmail, String email) {
    return 'Check $newEmail: if an email from us arrives, follow its steps to confirm the change. Until it\'s confirmed, your email stays $email. We also sent a notice about this request to $email.';
  }

  @override
  String get deleteAccountWhat => 'What happens';

  @override
  String get deleteAccountNow =>
      'Your account is deleted at once, and every device signed in to it is signed out, this phone too.';

  @override
  String get deleteAccountLater =>
      'After 30 days, the account and all its data are removed from our servers for good.';

  @override
  String get deleteAccountKeep =>
      'Until then, you can keep it: we\'ll email you a link to do that.';

  @override
  String get accountDeletedTitle => 'Account deleted';

  @override
  String get accountDeletedBody =>
      'This account was deleted. It will be removed for good, with all its data, 30 days after it was deleted. To keep it, open the link in the email we sent to its address when it was deleted, and choose a new password.';

  @override
  String get accountDeletedNotYou =>
      'If you didn\'t delete it, someone else may know your password. Keeping the account sets a new one.';

  @override
  String get accountDeletedNoEmail =>
      'Can\'t find the email? Use Forgot password to get the link again.';

  @override
  String get actionContinueWithGoogle => 'Continue with Google';

  @override
  String get orSeparator => 'or';

  @override
  String get errorGoogleFailed =>
      'Google sign-in didn\'t finish. Check that this phone has a Google account, then try again.';

  @override
  String get reauthGoogleBody =>
      'For your safety, confirm with the Google account you sign in with.';

  @override
  String get actionConfirmWithGoogle => 'Confirm with Google';

  @override
  String get reauthWrongGoogleAccount =>
      'That Google account isn\'t the one added to this account.';

  @override
  String get googleTitle => 'Google sign-in';

  @override
  String get googleAddBody =>
      'Add your Google account to sign in with it as well as with your password. You choose the Google account first, then confirm with your password.';

  @override
  String get actionAddGoogle => 'Add Google sign-in';

  @override
  String get googleAdded => 'Google sign-in was added.';

  @override
  String googleLinkedBody(String google) {
    return 'You can sign in with the Google account $google.';
  }

  @override
  String get actionRemoveGoogle => 'Remove Google sign-in';

  @override
  String get googleRemoveBody =>
      'After it\'s removed, you sign in with your email and password, and every other device is signed out.';

  @override
  String get googleRemoveNeedsPassword =>
      'Google is the only way to sign in to this account. To remove it, add a password first.';

  @override
  String get googleRemoved =>
      'Google sign-in was removed. Every other device was signed out.';

  @override
  String get errorGoogleLinkConflict =>
      'This Google account can\'t be added: it\'s already used to sign in to another account, or this account already has Google sign-in.';

  @override
  String get actionRestore => 'Restore';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionNotNow => 'Not now';

  @override
  String get databaseErrorSignInToRestore => 'Set aside and sign in';

  @override
  String get databaseErrorSetAside => 'Set-aside data';

  @override
  String get signInToRestoreTitle => 'Set your data aside and sign in?';

  @override
  String get signInToRestoreBody =>
      'The app will start empty, and the data on this phone stays set aside, not deleted. You can sign in to your account, but books can\'t come back from it yet: that needs sync, which comes in a later update.';

  @override
  String get signInToRestoreConfirm => 'Set aside and sign in';

  @override
  String get restoreFromAccountTitle => 'Your data is set aside';

  @override
  String get restoreFromAccountBody =>
      'The data that couldn\'t be opened is set aside on this phone, under Settings › Set-aside data. You can sign in to your account, but books can\'t come back from it yet: that needs sync, which comes in a later update.';

  @override
  String get restoreFromAccountSignedIn =>
      'Your account is signed in. Books can\'t come back from your account yet: that needs sync, which comes in a later update. What you set aside stays on this phone, under Settings › Set-aside data.';

  @override
  String get setAsideTitle => 'Set-aside data';

  @override
  String get setAsideBody =>
      'The app sets data aside instead of deleting it. Restore it to use it again, or delete it for good.';

  @override
  String get setAsideEmpty => 'Nothing is set aside on this phone.';

  @override
  String setAsideAt(String when) {
    return 'Set aside $when';
  }

  @override
  String get setAsideAtUnknown => 'Set aside (date unknown)';

  @override
  String get setAsideReasonStartFresh => 'When it couldn\'t be opened';

  @override
  String get setAsideReasonKeyAbsent => 'Its key was missing';

  @override
  String get setAsideReasonLegacy => 'By an earlier version of the app';

  @override
  String get setAsideReasonReplaced => 'When you restored other data';

  @override
  String get setAsideReasonRecordRebuilt =>
      'Found when the app repaired its list of data';

  @override
  String setAsideSize(String size) {
    return 'Size: $size';
  }

  @override
  String sizeKilobytes(String size) {
    return '$size KB';
  }

  @override
  String sizeMegabytes(String size) {
    return '$size MB';
  }

  @override
  String get setAsideNoKey =>
      'No key on this phone opens it, so it can\'t be restored.';

  @override
  String get setAsideRestoreTitle => 'Restore this data?';

  @override
  String get setAsideRestoreBody =>
      'The data you\'re using now will be set aside, not deleted, and this data becomes your current data. The app restarts.';

  @override
  String get setAsideDeleteTitle => 'Delete this data for good?';

  @override
  String get setAsideDeleteBody =>
      'It\'s deleted from this phone, with the key that opens it. It can\'t be restored afterwards.';

  @override
  String get setAsideDeleteBodyNoKey =>
      'It\'s deleted from this phone. It can\'t be restored afterwards.';

  @override
  String get setAsideRestoreRefused =>
      'This data can\'t be restored on this phone.';

  @override
  String get setAsideKeyUnreadable =>
      'This phone\'s secure storage didn\'t unlock the data\'s key. Try again later.';

  @override
  String get setAsideDeleted => 'Deleted.';

  @override
  String get setAsideFailed => 'That didn\'t work. Try again.';

  @override
  String get actionSkip => 'Skip';

  @override
  String onboardingStep(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get onboardingLanguageTitle => 'Choose your language';

  @override
  String get onboardingCurrencyTitle => 'Your currency';

  @override
  String get onboardingCurrencyBody =>
      'Your amounts are kept in this currency.';

  @override
  String get onboardingChangeCurrency => 'Change currency…';

  @override
  String get currencyPickerTitle => 'Choose a currency';

  @override
  String get currencyPickerSearch => 'Search by name or code';

  @override
  String get currencyPickerNone => 'No currency matches';

  @override
  String get currencyNamePkr => 'Pakistani Rupee';

  @override
  String get currencyNameUsd => 'US Dollar';

  @override
  String get currencyNameEur => 'Euro';

  @override
  String get currencyNameGbp => 'British Pound';

  @override
  String get currencyNameAed => 'United Arab Emirates Dirham';

  @override
  String get currencyNameSar => 'Saudi Riyal';

  @override
  String get currencyNameCny => 'Chinese Yuan';

  @override
  String get currencyNameInr => 'Indian Rupee';

  @override
  String get numberFormatTitle => 'Number format';

  @override
  String get numberGroupingSouthAsian => 'Lakh and crore';

  @override
  String get numberGroupingInternational => 'International';

  @override
  String get onboardingAccountTitle => 'Your account';

  @override
  String get onboardingAccountBody =>
      'Your data stays on this phone until you choose to back it up.';

  @override
  String get onboardingStartWithoutAccount => 'Start without an account';

  @override
  String onboardingSignedInAs(String email) {
    return 'Signed in as $email';
  }

  @override
  String get onboardingConsentTitle => 'Help improve the app';

  @override
  String get onboardingConsentQuestion => 'Share anonymous usage statistics?';

  @override
  String get consentNeverIncluded => 'Never amounts, notes, names or messages.';

  @override
  String get onboardingConsentYes => 'Yes, share';

  @override
  String get onboardingConsentNo => 'No, thanks';

  @override
  String get onboardingCrashReportsOn =>
      'Crash reports are on to help fix bugs; you can turn them off in Settings.';

  @override
  String get onboardingCrashReportsOff =>
      'Crash reports are off; you can turn them on in Settings.';

  @override
  String get settingsShareUsage =>
      'Share anonymous usage statistics. Never amounts, notes, names or messages.';

  @override
  String get guestNotBackedUp => 'Not backed up';

  @override
  String get guestBackupTitle => 'Your data is only on this phone';

  @override
  String get guestBackupBody =>
      'If this phone is lost or reset, it\'s gone. Create an account or sign in to back it up.';

  @override
  String get actionDismiss => 'Dismiss';

  @override
  String get maintenanceDefault =>
      'Our server is under maintenance. Everything on this phone keeps working; signing in and backup resume later.';
}
