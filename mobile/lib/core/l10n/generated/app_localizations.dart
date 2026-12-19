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
  /// **'Your data is still on this phone, but something went wrong while opening it. Update the app from Google Play, then try again.'**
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

  /// auth_link_requires_verification: the server sent the google_link_reset email (choose the password with its link within 1 hour; then Google sign-in works).
  ///
  /// In en, this message translates to:
  /// **'Check your email: choose your password with the link we sent (it lasts 1 hour), then try Google again.'**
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

  /// Button and screen title: sign in with email and password.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get actionSignIn;

  /// Button and screen title: create an account.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get actionCreateAccount;

  /// Button and screen title. Must match the label the emails use ("Forgot password", Email/Templates).
  ///
  /// In en, this message translates to:
  /// **'Forgot password'**
  String get actionForgotPassword;

  /// Button: sign out (this phone, or another device in Sessions).
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get actionSignOut;

  /// Button: go on after a finished step.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get actionContinue;

  /// Button: send the form (Forgot password).
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get actionSend;

  /// Button on "Check your email": make the same request again.
  ///
  /// In en, this message translates to:
  /// **'Send again'**
  String get actionSendAgain;

  /// Button on the verify banner: send the confirmation link again.
  ///
  /// In en, this message translates to:
  /// **'Send the link again'**
  String get actionSendLinkAgain;

  /// Button on "Check your email": open "Paste the link".
  ///
  /// In en, this message translates to:
  /// **'I have the link'**
  String get actionHaveLink;

  /// Button on "Check your email".
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get actionBackToSignIn;

  /// Button and screen title: paste an email link copied from an email app.
  ///
  /// In en, this message translates to:
  /// **'Paste the link'**
  String get actionPasteLink;

  /// Button: put the clipboard text in the field (read only on this tap).
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get actionPaste;

  /// Button: open the pasted email link.
  ///
  /// In en, this message translates to:
  /// **'Open the link'**
  String get actionOpenLink;

  /// Tooltip of the eye button in a password field.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get actionShowPassword;

  /// Tooltip of the eye button in a password field.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get actionHidePassword;

  /// Button on the reset-password and keep-account link screens.
  ///
  /// In en, this message translates to:
  /// **'Save password'**
  String get actionSavePassword;

  /// Button on the revert-email link screen.
  ///
  /// In en, this message translates to:
  /// **'Keep my old email'**
  String get actionKeepOldEmail;

  /// Button on Sessions: end every session but this one.
  ///
  /// In en, this message translates to:
  /// **'Sign out all other devices'**
  String get actionSignOutOthers;

  /// A form button after a 429, counting down Retry-After while it is under a minute.
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, =1{Try again in 1 second} other{Try again in {seconds} seconds}}'**
  String actionRetryIn(int seconds);

  /// The same button while Retry-After is a minute or more: whole minutes, rounded up.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{Try again in 1 minute} other{Try again in {minutes} minutes}}'**
  String actionRetryInMinutes(int minutes);

  /// Field label and section heading: email address.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get fieldEmail;

  /// Field label: password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get fieldPassword;

  /// Field label: the password being chosen.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get fieldNewPassword;

  /// Field label on "Paste the link".
  ///
  /// In en, this message translates to:
  /// **'Link from the email'**
  String get fieldLink;

  /// Under an empty field that must be filled.
  ///
  /// In en, this message translates to:
  /// **'Fill this in.'**
  String get errorFieldRequired;

  /// Live hint under a new password. count is code points after NFKC, as the server counts (PLAN §10.2).
  ///
  /// In en, this message translates to:
  /// **'{min} to {max} characters. You have {count}.'**
  String passwordRuleHelper(int min, int max, int count);

  /// Top of Create account.
  ///
  /// In en, this message translates to:
  /// **'Use an email address you can open: we send it a link to confirm it\'s yours.'**
  String get createAccountIntro;

  /// Button on Create account: go to Sign in.
  ///
  /// In en, this message translates to:
  /// **'I already have an account'**
  String get createAccountHaveOne;

  /// Top of Forgot password. Must not say whether the address has an account (PLAN §10.2).
  ///
  /// In en, this message translates to:
  /// **'Enter the email address of your account. If there\'s an account for it, we\'ll email the next steps there.'**
  String get forgotPasswordBody;

  /// "Check your email" screen title.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get checkEmailTitle;

  /// "Check your email", the same for every address (PLAN §10.2): it doesn't say whether an email was sent or how long a link lasts. email is the address typed.
  ///
  /// In en, this message translates to:
  /// **'Look for an email from us at {email}. If one arrives, open it and follow its steps. The email says how long its link works.'**
  String checkEmailBody(String email);

  /// "Check your email": what to do if nothing arrives.
  ///
  /// In en, this message translates to:
  /// **'Nothing after a few minutes? Check your spam folder and that the address is right, then send again.'**
  String get checkEmailNothing;

  /// Snackbar after "Send again", the same for every address.
  ///
  /// In en, this message translates to:
  /// **'Asked again. If an email is sent, it arrives in a few minutes.'**
  String get checkEmailSentAgain;

  /// Verify banner title (Home and Settings › Account).
  ///
  /// In en, this message translates to:
  /// **'Confirm your email address'**
  String get verifyBannerTitle;

  /// Verify banner: why it matters (PLAN §10.2's accepted risk). email is the account's address.
  ///
  /// In en, this message translates to:
  /// **'We sent a link to {email}. Until you confirm it, anyone who can open that inbox could reset your password and take over this account.'**
  String verifyBannerBody(String email);

  /// Snackbar after "Send the link again" on the verify banner.
  ///
  /// In en, this message translates to:
  /// **'If the address still needs confirming, a new link is on its way.'**
  String get verifyLinkSent;

  /// Top of "Paste the link".
  ///
  /// In en, this message translates to:
  /// **'Copy the whole link from our email, then paste it here.'**
  String get pasteLinkBody;

  /// "Paste the link": the clipboard had no text.
  ///
  /// In en, this message translates to:
  /// **'There\'s nothing to paste. Copy the link first.'**
  String get pasteLinkEmpty;

  /// "Paste the link": not one of our email links.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a link from our emails. Copy the whole link and try again.'**
  String get pasteLinkInvalid;

  /// An email-link screen opened without a usable link.
  ///
  /// In en, this message translates to:
  /// **'This link isn\'t complete. Copy the whole link from the email and paste it.'**
  String get linkIncomplete;

  /// An email-link screen while its request runs.
  ///
  /// In en, this message translates to:
  /// **'One moment…'**
  String get linkWorking;

  /// Title of the verify-email link screen.
  ///
  /// In en, this message translates to:
  /// **'Confirm your email'**
  String get linkVerifyTitle;

  /// The verify-email link worked.
  ///
  /// In en, this message translates to:
  /// **'Your email address is confirmed.'**
  String get linkVerifyDone;

  /// Title of the reset-password link screen.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password'**
  String get linkResetTitle;

  /// Top of the reset-password link screen.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password for your account. Every device signed in to it will be signed out.'**
  String get linkResetBody;

  /// The reset-password link worked (every session ended).
  ///
  /// In en, this message translates to:
  /// **'Your password is changed, and every device was signed out. Sign in with your new password.'**
  String get linkResetDone;

  /// Title of the confirm-email (address change) link screen.
  ///
  /// In en, this message translates to:
  /// **'Confirm your new email'**
  String get linkConfirmEmailTitle;

  /// The confirm-email link worked.
  ///
  /// In en, this message translates to:
  /// **'Your new email address is confirmed. Use it to sign in from now on.'**
  String get linkConfirmEmailDone;

  /// Title of the revert-email link screen ("this wasn't me", ADR-0029).
  ///
  /// In en, this message translates to:
  /// **'Keep your old email'**
  String get linkRevertTitle;

  /// Top of the revert-email link screen: what the revert does (ADR-0029).
  ///
  /// In en, this message translates to:
  /// **'Your account\'s email address was changed. If that wasn\'t you, keep your old address: this removes the account\'s password and Google sign-in and signs out every device. We then send your old address a link to choose a new password.'**
  String get linkRevertBody;

  /// The revert worked: the server sent a 1-hour password link to the old address (PasswordResetLink or AccountDeletionCancelled).
  ///
  /// In en, this message translates to:
  /// **'Your old address is back, and every device was signed out. Check that inbox for a link to choose a new password; it lasts 1 hour.'**
  String get linkRevertDone;

  /// Title of the restore-account link screen (the deletion email's "keep your account" link).
  ///
  /// In en, this message translates to:
  /// **'Keep your account'**
  String get linkRestoreTitle;

  /// Top of the restore-account link screen.
  ///
  /// In en, this message translates to:
  /// **'Your account is set to be deleted. To keep it, choose a new password; that cancels the deletion.'**
  String get linkRestoreBody;

  /// The restore-account link worked.
  ///
  /// In en, this message translates to:
  /// **'Your account is kept. Sign in with your new password.'**
  String get linkRestoreDone;

  /// The verify link is expired, used or wrong, and this screen can't send it again (signed out, or already confirmed). It must not say whether an account exists, or how long links last.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used. If your email address isn\'t confirmed yet, sign in and ask for a new link in Settings, then Account.'**
  String get linkVerifyRefused;

  /// The same, signed in and not confirmed: above the button actionSendLinkAgain, which it names.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used. Send the link again to ask for a new one.'**
  String get linkVerifyRefusedResend;

  /// The reset-password link is expired, used or wrong. Names the button actionForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used. Use Forgot password to ask for a new one.'**
  String get linkResetRefused;

  /// The confirm-new-email link is expired, used or wrong.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used. If your email address hasn\'t changed, start again from Settings, then Account.'**
  String get linkConfirmEmailRefused;

  /// The revert-email link ("Keep my old email") is expired, used or wrong.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used, so it can\'t bring your old address back. If you already used it, check your old inbox for a link to choose a new password.'**
  String get linkRevertRefused;

  /// The restore-account link ("Keep my account") is expired, used or wrong. Names the button actionForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used. If you already kept your account, sign in. If not, use Forgot password to ask for the link again.'**
  String get linkRestoreRefused;

  /// Settings screen title and its row in More. Must match "Settings, then Account" in the emails.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Settings › Account row and screen title. Must match "Settings, then Account" in the emails.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsAccount;

  /// Settings › Account row subtitle when signed out.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get accountNotSignedIn;

  /// Settings › Account when signed out.
  ///
  /// In en, this message translates to:
  /// **'You\'re not signed in on this phone.'**
  String get accountSignedOutBody;

  /// Settings › Account: the address is confirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get accountEmailConfirmed;

  /// Settings › Account: the address is not confirmed.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed yet'**
  String get accountEmailNotConfirmed;

  /// Under the row actionPasteLink in Settings, then Account.
  ///
  /// In en, this message translates to:
  /// **'For a link in our emails that didn\'t open in the app'**
  String get accountPasteLinkDetail;

  /// Settings › Account section heading.
  ///
  /// In en, this message translates to:
  /// **'Sign-in methods'**
  String get accountSignInMethods;

  /// Settings › Account: the account has a password.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get accountPasswordSet;

  /// Settings › Account: the account has no password.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get accountPasswordNotSet;

  /// Settings › Account: the Google sign-in row (a brand name; the emails write it in Latin letters in Urdu too).
  ///
  /// In en, this message translates to:
  /// **'Google'**
  String get accountGoogle;

  /// Settings › Account: Google is linked but has no display name.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get accountGoogleAdded;

  /// Settings › Account: Google is not linked.
  ///
  /// In en, this message translates to:
  /// **'Not added'**
  String get accountGoogleNotAdded;

  /// Settings › Account section heading for Sessions and Sign out.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get accountDevices;

  /// Sessions screen title and its row.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessionsTitle;

  /// Sessions row subtitle.
  ///
  /// In en, this message translates to:
  /// **'The devices signed in to this account'**
  String get sessionsDetail;

  /// Sessions: marks the current device.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get sessionThisDevice;

  /// Sessions row: platform (Android or iOS), app version, and when it was last active (a localized date and time).
  ///
  /// In en, this message translates to:
  /// **'{platform} · version {version} · last active {lastSeen}'**
  String sessionDetails(String platform, String version, String lastSeen);

  /// Sessions: tooltip of a device's sign-out button. device is its name.
  ///
  /// In en, this message translates to:
  /// **'Sign out {device}'**
  String sessionSignOutDevice(String device);

  /// Sessions: confirmation title. device is its name.
  ///
  /// In en, this message translates to:
  /// **'Sign out {device}?'**
  String sessionSignOutDeviceTitle(String device);

  /// Sessions: confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Sign out all other devices?'**
  String get signOutOthersTitle;

  /// Sessions: confirmation text.
  ///
  /// In en, this message translates to:
  /// **'To use this account there again, sign in on that device.'**
  String get signOutDeviceBody;

  /// Settings › Account: confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Sign out of this phone?'**
  String get signOutConfirmTitle;

  /// Settings › Account: confirmation text.
  ///
  /// In en, this message translates to:
  /// **'To use your account here again, you\'ll need to sign in.'**
  String get signOutConfirmBody;

  /// Snackbar after a sign-out.
  ///
  /// In en, this message translates to:
  /// **'Signed out'**
  String get signedOut;

  /// Re-auth sheet: the main button.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get actionConfirm;

  /// Closes a finished account action.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get actionDone;

  /// Delete account: the destructive button.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get actionDeleteAccount;

  /// Deleted-account notice: opens the deleted-account screen.
  ///
  /// In en, this message translates to:
  /// **'What now?'**
  String get actionWhatNow;

  /// Change email: the field label.
  ///
  /// In en, this message translates to:
  /// **'New email'**
  String get fieldNewEmail;

  /// Settings › Account: row and screen title.
  ///
  /// In en, this message translates to:
  /// **'Change email'**
  String get accountChangeEmail;

  /// Settings › Account: row and screen title when the account has a password.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get accountChangePassword;

  /// Settings › Account: row and screen title when the account has no password.
  ///
  /// In en, this message translates to:
  /// **'Add a password'**
  String get accountAddPassword;

  /// Settings › Account: row and screen title.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDelete;

  /// Settings › Account: a Google sign-in that isn't inbox-proven (B1). google is the Google account's address.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in for {google} isn\'t confirmed through this account\'s email, so changing or resetting your password will remove it. You can add it again afterwards.'**
  String accountGoogleUnproven(String google);

  /// Re-auth sheet: title.
  ///
  /// In en, this message translates to:
  /// **'Confirm it\'s you'**
  String get reauthTitle;

  /// Re-auth sheet: text.
  ///
  /// In en, this message translates to:
  /// **'For your safety, enter your password to continue.'**
  String get reauthBody;

  /// Re-auth sheet: a wrong password. Never says how many tries are left.
  ///
  /// In en, this message translates to:
  /// **'That password isn\'t right.'**
  String get reauthWrongPassword;

  /// Change password: text.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password. Every other device signed in to your account will be signed out.'**
  String get changePasswordBody;

  /// Add a password: text.
  ///
  /// In en, this message translates to:
  /// **'Add a password, so you can also sign in with your email. Every other device signed in to your account will be signed out.'**
  String get addPasswordBody;

  /// Change password: before the change, for a Google sign-in that isn't inbox-proven (B1). google is the Google account's address.
  ///
  /// In en, this message translates to:
  /// **'This also removes Google sign-in for {google}, because it isn\'t confirmed through this account\'s email. You can add it again afterwards in Settings, then Account.'**
  String changePasswordGoogleWarning(String google);

  /// Change password: done.
  ///
  /// In en, this message translates to:
  /// **'Your password was changed. Every other device was signed out.'**
  String get passwordChangedDone;

  /// Add a password: done.
  ///
  /// In en, this message translates to:
  /// **'Your password was added. Every other device was signed out.'**
  String get passwordAddedDone;

  /// Change password: done, for each Google sign-in the server removed. google is the Google account's address.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in for {google} was removed. You can add it again in Settings, then Account.'**
  String passwordGoogleRemoved(String google);

  /// Change email: text.
  ///
  /// In en, this message translates to:
  /// **'Enter the new address. Your email stays the same until the change is confirmed from the new address.'**
  String get changeEmailBody;

  /// Change email: after the request. The same for every new address, taken or not (PLAN §10.2): an email arrives only if the address is free, so it says "if" (owner, push 4 review). newEmail is the address typed, email the account's current one.
  ///
  /// In en, this message translates to:
  /// **'Check {newEmail}: if an email from us arrives, follow its steps to confirm the change. Until it\'s confirmed, your email stays {email}. We also sent a notice about this request to {email}.'**
  String changeEmailSent(String newEmail, String email);

  /// Delete account: heading.
  ///
  /// In en, this message translates to:
  /// **'What happens'**
  String get deleteAccountWhat;

  /// Delete account: what happens now.
  ///
  /// In en, this message translates to:
  /// **'Your account is deleted at once, and every device signed in to it is signed out, this phone too.'**
  String get deleteAccountNow;

  /// Delete account: what happens later (ADR-0029).
  ///
  /// In en, this message translates to:
  /// **'After 30 days, the account and all its data are removed from our servers for good.'**
  String get deleteAccountLater;

  /// Delete account: how to keep it.
  ///
  /// In en, this message translates to:
  /// **'Until then, you can keep it: we\'ll email you a link to do that.'**
  String get deleteAccountKeep;

  /// Deleted-account screen: title.
  ///
  /// In en, this message translates to:
  /// **'Account deleted'**
  String get accountDeletedTitle;

  /// Deleted-account screen: true whether it was deleted on this phone or elsewhere.
  ///
  /// In en, this message translates to:
  /// **'This account was deleted. It will be removed for good, with all its data, 30 days after it was deleted. To keep it, open the link in the email we sent to its address when it was deleted, and choose a new password.'**
  String get accountDeletedBody;

  /// Deleted-account screen: if it was someone else.
  ///
  /// In en, this message translates to:
  /// **'If you didn\'t delete it, someone else may know your password. Keeping the account sets a new one.'**
  String get accountDeletedNotYou;

  /// Deleted-account screen: Forgot password resends the link for a deleted account.
  ///
  /// In en, this message translates to:
  /// **'Can\'t find the email? Use Forgot password to get the link again.'**
  String get accountDeletedNoEmail;

  /// Sign in and Create account: the Google button (2C push 5).
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get actionContinueWithGoogle;

  /// Between the email form and the Google button.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orSeparator;

  /// App-only google_failed: Google's chooser on the phone failed for a reason other than closing it (interrupted, or no Google account to choose).
  ///
  /// In en, this message translates to:
  /// **'Google sign-in didn\'t finish. Check that this phone has a Google account, then try again.'**
  String get errorGoogleFailed;

  /// Re-auth sheet, for an account without a password: it confirms with Google.
  ///
  /// In en, this message translates to:
  /// **'For your safety, confirm with the Google account you sign in with.'**
  String get reauthGoogleBody;

  /// Re-auth sheet: confirm with the account's Google account instead of the password.
  ///
  /// In en, this message translates to:
  /// **'Confirm with Google'**
  String get actionConfirmWithGoogle;

  /// Re-auth sheet: the Google account chosen isn't the account's own (auth_invalid_credentials after a Google re-auth). It doesn't count toward the five wrong passwords.
  ///
  /// In en, this message translates to:
  /// **'That Google account isn\'t the one added to this account.'**
  String get reauthWrongGoogleAccount;

  /// Settings › Account › Google: the screen's title.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in'**
  String get googleTitle;

  /// Google screen, before adding: the order of the steps (PLAN §10.2: the Google account first, then a password re-auth).
  ///
  /// In en, this message translates to:
  /// **'Add your Google account to sign in with it as well as with your password. You choose the Google account first, then confirm with your password.'**
  String get googleAddBody;

  /// Google screen: the add button.
  ///
  /// In en, this message translates to:
  /// **'Add Google sign-in'**
  String get actionAddGoogle;

  /// Google screen: after adding.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in was added.'**
  String get googleAdded;

  /// Google screen: the linked Google account. google is its address, as Google gave it.
  ///
  /// In en, this message translates to:
  /// **'You can sign in with the Google account {google}.'**
  String googleLinkedBody(String google);

  /// Google screen: the remove button (destructive).
  ///
  /// In en, this message translates to:
  /// **'Remove Google sign-in'**
  String get actionRemoveGoogle;

  /// Google screen: what removing does (the server ends every other session).
  ///
  /// In en, this message translates to:
  /// **'After it\'s removed, you sign in with your email and password, and every other device is signed out.'**
  String get googleRemoveBody;

  /// Google screen, an account without a password: removing isn't offered (auth_last_sign_in_method).
  ///
  /// In en, this message translates to:
  /// **'Google is the only way to sign in to this account. To remove it, add a password first.'**
  String get googleRemoveNeedsPassword;

  /// Google screen: after removing.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in was removed. Every other device was signed out.'**
  String get googleRemoved;

  /// Adding Google while signed in: auth_provider_conflict (the server's two cases; the caller holds that Google account).
  ///
  /// In en, this message translates to:
  /// **'This Google account can\'t be added: it\'s already used to sign in to another account, or this account already has Google sign-in.'**
  String get errorGoogleLinkConflict;

  /// Set-aside data: restore one as the current data (2C push 6).
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get actionRestore;

  /// Set-aside data: delete one for good.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// The screen after "Set aside and sign in": go to Home without signing in.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get actionNotNow;

  /// Database error screen: set the data aside, then sign in (2C plan §2.3). The same words as its confirmation button. Not offered for a full disk.
  ///
  /// In en, this message translates to:
  /// **'Set aside and sign in'**
  String get databaseErrorSignInToRestore;

  /// Database error screen: opens the set-aside data, when there is any.
  ///
  /// In en, this message translates to:
  /// **'Set-aside data'**
  String get databaseErrorSetAside;

  /// Confirmation before "Set aside and sign in" on the database error screen.
  ///
  /// In en, this message translates to:
  /// **'Set your data aside and sign in?'**
  String get signInToRestoreTitle;

  /// "Set aside and sign in" confirmation: until sync (Phase 3) nothing comes back yet, and the text says so.
  ///
  /// In en, this message translates to:
  /// **'The app will start empty, and the data on this phone stays set aside, not deleted. You can sign in to your account, but books can\'t come back from it yet: that needs sync, which comes in a later update.'**
  String get signInToRestoreBody;

  /// "Set aside and sign in" confirmation button; the error screen's button has the same words.
  ///
  /// In en, this message translates to:
  /// **'Set aside and sign in'**
  String get signInToRestoreConfirm;

  /// The screen the app opens on after "Set aside and sign in".
  ///
  /// In en, this message translates to:
  /// **'Your data is set aside'**
  String get restoreFromAccountTitle;

  /// The screen after "Set aside and sign in", signed out.
  ///
  /// In en, this message translates to:
  /// **'The data that couldn\'t be opened is set aside on this phone, under Settings › Set-aside data. You can sign in to your account, but books can\'t come back from it yet: that needs sync, which comes in a later update.'**
  String get restoreFromAccountBody;

  /// The screen after "Set aside and sign in", signed in: books can't come back from the account before sync (the owner's wording, push 6b).
  ///
  /// In en, this message translates to:
  /// **'Your account is signed in. Books can\'t come back from your account yet: that needs sync, which comes in a later update. What you set aside stays on this phone, under Settings › Set-aside data.'**
  String get restoreFromAccountSignedIn;

  /// The set-aside data screen's title, and its row in Settings.
  ///
  /// In en, this message translates to:
  /// **'Set-aside data'**
  String get setAsideTitle;

  /// Set-aside data: what it is.
  ///
  /// In en, this message translates to:
  /// **'The app sets data aside instead of deleting it. Restore it to use it again, or delete it for good.'**
  String get setAsideBody;

  /// Set-aside data: the list is empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing is set aside on this phone.'**
  String get setAsideEmpty;

  /// A set-aside file's title: its date and time.
  ///
  /// In en, this message translates to:
  /// **'Set aside {when}'**
  String setAsideAt(String when);

  /// A set-aside file whose date isn't known.
  ///
  /// In en, this message translates to:
  /// **'Set aside (date unknown)'**
  String get setAsideAtUnknown;

  /// Why a file was set aside: Start fresh or Set aside and sign in, both on the screen that says the data can't be opened.
  ///
  /// In en, this message translates to:
  /// **'When it couldn\'t be opened'**
  String get setAsideReasonStartFresh;

  /// Why a file was set aside: its key entry was gone.
  ///
  /// In en, this message translates to:
  /// **'Its key was missing'**
  String get setAsideReasonKeyAbsent;

  /// Why a file was set aside: by a version before the key record.
  ///
  /// In en, this message translates to:
  /// **'By an earlier version of the app'**
  String get setAsideReasonLegacy;

  /// Why a file was set aside: another file was restored in its place.
  ///
  /// In en, this message translates to:
  /// **'When you restored other data'**
  String get setAsideReasonReplaced;

  /// Why a file is listed: found when a damaged key record was rebuilt.
  ///
  /// In en, this message translates to:
  /// **'Found when the app repaired its list of data'**
  String get setAsideReasonRecordRebuilt;

  /// A set-aside file's size, for example "2.4 MB".
  ///
  /// In en, this message translates to:
  /// **'Size: {size}'**
  String setAsideSize(String size);

  /// A size in kilobytes.
  ///
  /// In en, this message translates to:
  /// **'{size} KB'**
  String sizeKilobytes(String size);

  /// A size in megabytes, with one decimal.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String sizeMegabytes(String size);

  /// A set-aside file without a key entry: delete only.
  ///
  /// In en, this message translates to:
  /// **'No key on this phone opens it, so it can\'t be restored.'**
  String get setAsideNoKey;

  /// Confirmation before a restore.
  ///
  /// In en, this message translates to:
  /// **'Restore this data?'**
  String get setAsideRestoreTitle;

  /// Restore confirmation.
  ///
  /// In en, this message translates to:
  /// **'The data you\'re using now will be set aside, not deleted, and this data becomes your current data. The app restarts.'**
  String get setAsideRestoreBody;

  /// Confirmation before deleting a set-aside file.
  ///
  /// In en, this message translates to:
  /// **'Delete this data for good?'**
  String get setAsideDeleteTitle;

  /// Delete confirmation for a file whose key is stored.
  ///
  /// In en, this message translates to:
  /// **'It\'s deleted from this phone, with the key that opens it. It can\'t be restored afterwards.'**
  String get setAsideDeleteBody;

  /// Delete confirmation for a file with no stored key.
  ///
  /// In en, this message translates to:
  /// **'It\'s deleted from this phone. It can\'t be restored afterwards.'**
  String get setAsideDeleteBodyNoKey;

  /// A restore refused before anything changed: no key opens it, or it's damaged or gone.
  ///
  /// In en, this message translates to:
  /// **'This data can\'t be restored on this phone.'**
  String get setAsideRestoreRefused;

  /// A restore refused because the key entry couldn't be read; it may work later.
  ///
  /// In en, this message translates to:
  /// **'This phone\'s secure storage didn\'t unlock the data\'s key. Try again later.'**
  String get setAsideKeyUnreadable;

  /// After a set-aside file was deleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted.'**
  String get setAsideDeleted;

  /// Set-aside data: listing or deleting failed.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work. Try again.'**
  String get setAsideFailed;

  /// Button that skips an optional onboarding step.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get actionSkip;

  /// Onboarding: which step this is.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String onboardingStep(int current, int total);

  /// Onboarding step 1: title above English and Urdu.
  ///
  /// In en, this message translates to:
  /// **'Choose your language'**
  String get onboardingLanguageTitle;

  /// Onboarding step 2: title.
  ///
  /// In en, this message translates to:
  /// **'Your currency'**
  String get onboardingCurrencyTitle;

  /// Onboarding step 2: what the currency is for.
  ///
  /// In en, this message translates to:
  /// **'Your amounts are kept in this currency.'**
  String get onboardingCurrencyBody;

  /// Onboarding step 2: opens the list of currencies.
  ///
  /// In en, this message translates to:
  /// **'Change currency…'**
  String get onboardingChangeCurrency;

  /// Title of the searchable list of currencies.
  ///
  /// In en, this message translates to:
  /// **'Choose a currency'**
  String get currencyPickerTitle;

  /// Hint of the currency search field.
  ///
  /// In en, this message translates to:
  /// **'Search by name or code'**
  String get currencyPickerSearch;

  /// The currency search found nothing.
  ///
  /// In en, this message translates to:
  /// **'No currency matches'**
  String get currencyPickerNone;

  /// Currency name for PKR (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'Pakistani Rupee'**
  String get currencyNamePkr;

  /// Currency name for USD (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'US Dollar'**
  String get currencyNameUsd;

  /// Currency name for EUR (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'Euro'**
  String get currencyNameEur;

  /// Currency name for GBP (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'British Pound'**
  String get currencyNameGbp;

  /// Currency name for AED (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'United Arab Emirates Dirham'**
  String get currencyNameAed;

  /// Currency name for SAR (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'Saudi Riyal'**
  String get currencyNameSar;

  /// Currency name for CNY (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'Chinese Yuan'**
  String get currencyNameCny;

  /// Currency name for INR (the English matches the currency table).
  ///
  /// In en, this message translates to:
  /// **'Indian Rupee'**
  String get currencyNameInr;

  /// Onboarding step 3 title, and the Settings row and dialog for digit grouping.
  ///
  /// In en, this message translates to:
  /// **'Number format'**
  String get numberFormatTitle;

  /// Digit grouping 12,34,567 (the sample is shown under it).
  ///
  /// In en, this message translates to:
  /// **'Lakh and crore'**
  String get numberGroupingSouthAsian;

  /// Digit grouping 1,234,567 (the sample is shown under it).
  ///
  /// In en, this message translates to:
  /// **'International'**
  String get numberGroupingInternational;

  /// Onboarding step 4: title.
  ///
  /// In en, this message translates to:
  /// **'Your account'**
  String get onboardingAccountTitle;

  /// Onboarding step 4: why an account is optional.
  ///
  /// In en, this message translates to:
  /// **'Your data stays on this phone until you choose to back it up.'**
  String get onboardingAccountBody;

  /// Onboarding step 4: use the app as a guest.
  ///
  /// In en, this message translates to:
  /// **'Start without an account'**
  String get onboardingStartWithoutAccount;

  /// Onboarding step 4 when already signed in.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {email}'**
  String onboardingSignedInAs(String email);

  /// Onboarding step 7 and the Settings switch: the analytics choice (SPEC §2.6).
  ///
  /// In en, this message translates to:
  /// **'Help improve the app'**
  String get onboardingConsentTitle;

  /// Onboarding step 7: the question.
  ///
  /// In en, this message translates to:
  /// **'Share anonymous usage statistics?'**
  String get onboardingConsentQuestion;

  /// What usage statistics never contain (onboarding step 7, the Settings switch).
  ///
  /// In en, this message translates to:
  /// **'Never amounts, notes, names or messages.'**
  String get consentNeverIncluded;

  /// Onboarding step 7: agree to usage statistics.
  ///
  /// In en, this message translates to:
  /// **'Yes, share'**
  String get onboardingConsentYes;

  /// Onboarding step 7: refuse usage statistics.
  ///
  /// In en, this message translates to:
  /// **'No, thanks'**
  String get onboardingConsentNo;

  /// Onboarding step 7, when crash reports are on (ADR-0003).
  ///
  /// In en, this message translates to:
  /// **'Crash reports are on to help fix bugs; you can turn them off in Settings.'**
  String get onboardingCrashReportsOn;

  /// Onboarding step 7, when crash reports were turned off before.
  ///
  /// In en, this message translates to:
  /// **'Crash reports are off; you can turn them on in Settings.'**
  String get onboardingCrashReportsOff;

  /// Settings: what the Help improve the app switch does.
  ///
  /// In en, this message translates to:
  /// **'Share anonymous usage statistics. Never amounts, notes, names or messages.'**
  String get settingsShareUsage;

  /// Header indicator while no one is signed in (guest mode).
  ///
  /// In en, this message translates to:
  /// **'Not backed up'**
  String get guestNotBackedUp;

  /// Guest mode sheet: title.
  ///
  /// In en, this message translates to:
  /// **'Your data is only on this phone'**
  String get guestBackupTitle;

  /// Guest mode sheet: why to back up.
  ///
  /// In en, this message translates to:
  /// **'If this phone is lost or reset, it\'s gone. Create an account or sign in to back it up.'**
  String get guestBackupBody;

  /// Tooltip of the button that hides a notice (a remote notice on Home).
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get actionDismiss;

  /// Maintenance banner, when the server sends no message of its own.
  ///
  /// In en, this message translates to:
  /// **'Our server is under maintenance. Everything on this phone keeps working; signing in and backup resume later.'**
  String get maintenanceDefault;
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
