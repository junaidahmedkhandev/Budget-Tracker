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
}
