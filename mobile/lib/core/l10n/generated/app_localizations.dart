import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ur.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ur'),
  ];

  /// The product name. A placeholder until the name is chosen (ADR-0016, ADR-0019).
  ///
  /// In en, this message translates to:
  /// **'Budget Tracker'**
  String get appName;

  /// Bottom navigation: the home tab.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Bottom navigation: the transactions tab.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get navTransactions;

  /// Bottom navigation: opens the add-transaction screen.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get navAdd;

  /// Bottom navigation: the reports tab.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get navReports;

  /// Bottom navigation: the more tab (settings, help, books).
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get navMore;

  /// Title of the add-transaction screen.
  ///
  /// In en, this message translates to:
  /// **'Add transaction'**
  String get addTransactionTitle;

  /// Button or tooltip that closes the current screen.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// Empty state on a screen that has no content yet.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get emptyNothingHereYet;

  /// Settings row and dialog title for the app language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// The English language, always written in English so people can find it.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// The Urdu language, always written in Urdu so people can find it.
  ///
  /// In en, this message translates to:
  /// **'اردو'**
  String get languageUrdu;

  /// Settings switch for crash reporting (ADR-0003).
  ///
  /// In en, this message translates to:
  /// **'Send crash reports'**
  String get settingsCrashReports;

  /// Explains what crash reports contain.
  ///
  /// In en, this message translates to:
  /// **'Helps fix problems. Reports never include amounts, names or notes.'**
  String get settingsCrashReportsDetail;

  /// Title of the screen shown when this app version is no longer supported.
  ///
  /// In en, this message translates to:
  /// **'Update required'**
  String get forcedUpdateTitle;

  /// Body of the forced-update screen.
  ///
  /// In en, this message translates to:
  /// **'This version is no longer supported. Update the app to keep using it. Your data stays on this phone.'**
  String get forcedUpdateBody;

  /// Button that opens the app's store page.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get forcedUpdateAction;

  /// Shown when the store page can't be opened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the store. Update the app from Google Play.'**
  String get forcedUpdateStoreUnavailable;

  /// Button that tries an action again.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get actionRetry;

  /// Button that closes a dialog without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// Title of the screen shown when the phone's secure storage can't unlock the app's data (ADR-0002).
  ///
  /// In en, this message translates to:
  /// **'Your data can\'t be opened right now'**
  String get databaseErrorTitle;

  /// Body of the data error screen.
  ///
  /// In en, this message translates to:
  /// **'Your data is still on this phone. The phone\'s secure storage didn\'t unlock it, which sometimes happens after a system update. Try again, or restart the phone and open the app again.'**
  String get databaseErrorBody;

  /// Body of the data error screen when opening failed for a likely temporary reason: busy, locked, an I/O error, or the file couldn't be opened (ADR-0002).
  ///
  /// In en, this message translates to:
  /// **'Your data is still on this phone, but the phone couldn\'t open it just now. This can happen when the phone is busy. Try again, or restart the phone and open the app again.'**
  String get databaseErrorBodyTemporary;

  /// Body of the data error screen when the phone has no space left (ADR-0002). Only Try again is offered: setting the data aside wouldn't free any space.
  ///
  /// In en, this message translates to:
  /// **'Your data is still on this phone, but the phone\'s storage is full, so the app can\'t open it. Free up some space, then try again.'**
  String get databaseErrorBodyDiskFull;

  /// Body of the data error screen for an unexpected error, most likely a bug that an update fixes (ADR-0002). Only Try again is offered.
  ///
  /// In en, this message translates to:
  /// **'Your data is still on this phone, but something went wrong while opening it. Update the app from the Play Store, then try again.'**
  String get databaseErrorBodyUnexpected;

  /// Body of the data error screen when the data file is damaged or not in the expected format (ADR-0002). Start fresh is offered at once.
  ///
  /// In en, this message translates to:
  /// **'Your data is still on this phone, but its file looks damaged, so the app can\'t open it. You can try again, or set it aside and start fresh. The damaged file is kept, not deleted.'**
  String get databaseErrorBodyDamaged;

  /// Title of the error screen when starting failed for a reason outside the data, such as the app's files folder or version (ADR-0002). Only Try again is offered.
  ///
  /// In en, this message translates to:
  /// **'The app couldn\'t start'**
  String get appStartErrorTitle;

  /// Body of the app start error screen.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while the app was starting. Your data hasn\'t changed. Try again, or restart the phone and open the app again.'**
  String get appStartErrorBody;

  /// Shown after a retry on the app start error screen fails.
  ///
  /// In en, this message translates to:
  /// **'It still couldn\'t start.'**
  String get appStartErrorRetryFailed;

  /// Shown after a retry on the data error screen fails.
  ///
  /// In en, this message translates to:
  /// **'Still can\'t open it.'**
  String get databaseErrorRetryFailed;

  /// Button offered after retries keep failing: sets the old data aside and starts empty.
  ///
  /// In en, this message translates to:
  /// **'Start fresh'**
  String get databaseErrorStartFresh;

  /// Title of the confirmation before setting the data aside.
  ///
  /// In en, this message translates to:
  /// **'Set your data aside and start fresh?'**
  String get databaseStartFreshTitle;

  /// Body of the start-fresh confirmation. Says only what is true after every reason (ADR-0002): the file is kept, but after a wrong or damaged key the key that opens it may be gone.
  ///
  /// In en, this message translates to:
  /// **'The app will start empty, and you won\'t see your current data in it. That data stays on this phone, set aside and not deleted. Uninstalling the app or clearing its storage deletes it.'**
  String get databaseStartFreshBody;

  /// Confirms setting the data aside and starting empty.
  ///
  /// In en, this message translates to:
  /// **'Set aside and start fresh'**
  String get databaseStartFreshConfirm;

  /// Screen-reader label for an amount hidden by privacy mode.
  ///
  /// In en, this message translates to:
  /// **'Amount hidden'**
  String get amountHidden;

  /// Keypad key that deletes the last digit.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get keypadDelete;

  /// Keypad key for the decimal point.
  ///
  /// In en, this message translates to:
  /// **'Decimal point'**
  String get keypadDecimal;

  /// Keypad key: add.
  ///
  /// In en, this message translates to:
  /// **'Plus'**
  String get keypadPlus;

  /// Keypad key: subtract.
  ///
  /// In en, this message translates to:
  /// **'Minus'**
  String get keypadMinus;

  /// Keypad key: multiply.
  ///
  /// In en, this message translates to:
  /// **'Times'**
  String get keypadTimes;

  /// Keypad key: divide.
  ///
  /// In en, this message translates to:
  /// **'Divide'**
  String get keypadDivide;

  /// Badge on a transaction that hasn't cleared yet.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get badgePending;

  /// Screen-reader label for the receipt badge on a transaction.
  ///
  /// In en, this message translates to:
  /// **'Has a receipt'**
  String get badgeAttachment;

  /// Text shown on a budget bar when spending is above the budget.
  ///
  /// In en, this message translates to:
  /// **'Over budget'**
  String get budgetOver;

  /// Screen-reader label for the pace marker on a budget bar.
  ///
  /// In en, this message translates to:
  /// **'Expected by today'**
  String get budgetPace;

  /// Screen-reader label while content loads.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get stateLoading;

  /// Button on an error state that retries.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get stateErrorRetry;

  /// Sync status: everything is saved to the server.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get syncSynced;

  /// Sync status: sending and receiving changes.
  ///
  /// In en, this message translates to:
  /// **'Syncing'**
  String get syncSyncing;

  /// Sync status: no connection; changes are kept on the phone.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get syncOffline;

  /// Sync status: the last sync failed.
  ///
  /// In en, this message translates to:
  /// **'Sync problem'**
  String get syncError;

  /// Sync status: changes on this phone not yet sent.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change waiting} other{{count} changes waiting}}'**
  String syncPending(int count);

  /// An error without its own message. reference is the server correlation ID (PLAN §10.5).
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again. If it keeps happening, contact support with this reference: {reference}'**
  String errorGeneric(String reference);

  /// An error without its own message, when the server gave no reference.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGenericNoReference;

  /// No answer from the server: offline, unreachable or too slow.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline, or the server can\'t be reached. Check your connection and try again.'**
  String get errorNetworkUnavailable;

  /// rate_limited (429). The screen shows a countdown next to it.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Please wait a little and try again.'**
  String get errorRateLimited;

  /// service_maintenance or config_unavailable (503).
  ///
  /// In en, this message translates to:
  /// **'The service isn\'t available right now. Please try again later.'**
  String get errorServiceUnavailable;

  /// app_version_unsupported (426).
  ///
  /// In en, this message translates to:
  /// **'This version of the app is no longer supported. Please update it.'**
  String get errorAppVersionUnsupported;

  /// validation_failed without a field message of its own.
  ///
  /// In en, this message translates to:
  /// **'Some details aren\'t right. Check them and try again.'**
  String get errorValidationFailed;

  /// auth_invalid_credentials: says nothing about which part was wrong (no account enumeration).
  ///
  /// In en, this message translates to:
  /// **'That email or password isn\'t right.'**
  String get errorAuthInvalidCredentials;

  /// The server ended the session (revoked, reused, expired or invalid tokens).
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Please sign in again.'**
  String get errorAuthSessionEnded;

  /// auth_account_deactivated: the account was deleted.
  ///
  /// In en, this message translates to:
  /// **'This account was deleted.'**
  String get errorAuthAccountDeactivated;

  /// auth_social_token_invalid: Google sign-in failed.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in didn\'t work. Please try again.'**
  String get errorAuthSocialTokenInvalid;

  /// auth_reauth_required: the user must confirm their identity again.
  ///
  /// In en, this message translates to:
  /// **'Please confirm it\'s you again.'**
  String get errorAuthReauthRequired;

  /// auth_email_not_verified.
  ///
  /// In en, this message translates to:
  /// **'Confirm your email address first, using the link we sent you.'**
  String get errorAuthEmailNotVerified;

  /// auth_link_requires_verification: a password-reset email was sent.
  ///
  /// In en, this message translates to:
  /// **'Check your email: confirm your password with the link we sent, then add Google.'**
  String get errorAuthLinkRequiresVerification;

  /// auth_link_requires_sign_in: says nothing about the account's state. 'Settings, then Account' and 'Forgot password' must match the screens' labels.
  ///
  /// In en, this message translates to:
  /// **'To use Google with this email, sign in another way first, then add Google in Settings, then Account. If you can\'t sign in, use Forgot password.'**
  String get errorAuthLinkRequiresSignIn;

  /// auth_provider_conflict.
  ///
  /// In en, this message translates to:
  /// **'This email\'s account is linked to a different Google account.'**
  String get errorAuthProviderConflict;

  /// auth_last_sign_in_method: removing Google would leave no way to sign in.
  ///
  /// In en, this message translates to:
  /// **'Add a password first, so you can still sign in.'**
  String get errorAuthLastSignInMethod;

  /// auth_sign_in_conflict: two sign-ins on one device at once.
  ///
  /// In en, this message translates to:
  /// **'Another sign-in was happening at the same time. Please try again.'**
  String get errorAuthSignInConflict;

  /// auth_provider_unavailable (503).
  ///
  /// In en, this message translates to:
  /// **'Google sign-in isn\'t available right now. Please try again later.'**
  String get errorAuthProviderUnavailable;

  /// email_address_taken (409).
  ///
  /// In en, this message translates to:
  /// **'Another account already uses this email address.'**
  String get errorEmailAddressTaken;

  /// Field code email_invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get errorEmailInvalid;

  /// Field code email_unchanged.
  ///
  /// In en, this message translates to:
  /// **'That\'s already your email address.'**
  String get errorEmailUnchanged;

  /// Field code password_too_short. min is 10.
  ///
  /// In en, this message translates to:
  /// **'Use at least {min} characters.'**
  String errorPasswordTooShort(int min);

  /// Field code password_too_long. max is 128.
  ///
  /// In en, this message translates to:
  /// **'Use at most {max} characters.'**
  String errorPasswordTooLong(int max);

  /// Field code password_common.
  ///
  /// In en, this message translates to:
  /// **'This password is too common. Choose another one.'**
  String get errorPasswordCommon;

  /// Field code password_breached: found in a known data breach.
  ///
  /// In en, this message translates to:
  /// **'This password has appeared in a data breach. Choose another one.'**
  String get errorPasswordBreached;

  /// Field code password_invalid.
  ///
  /// In en, this message translates to:
  /// **'This password has characters that can\'t be used.'**
  String get errorPasswordInvalid;

  /// Field code token_invalid: an email link that is expired, used or wrong.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used. Ask for a new one.'**
  String get errorTokenInvalid;

  /// Field code verify_requires_sign_in (the owner's words, 2b review item 2; the website uses the same text in 2F). Labels must match the screens.
  ///
  /// In en, this message translates to:
  /// **'Open this link in the app while signed in to that account. Or use Forgot password: it confirms the address but removes the Google sign-in that wasn\'t confirmed; you can add Google again in Settings, then Account.'**
  String get errorVerifyRequiresSignIn;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ur'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ur':
      return AppLocalizationsUr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
