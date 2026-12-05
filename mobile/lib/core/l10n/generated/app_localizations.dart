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

  /// Body of the start-fresh confirmation. The old file and its key entry are both kept (ADR-0002); they are lost only with the app's storage.
  ///
  /// In en, this message translates to:
  /// **'The app will start empty, and you won\'t see your current data in it. That data isn\'t deleted: it stays on this phone, set aside together with what\'s needed to open it. Uninstalling the app or clearing its storage deletes it.'**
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
