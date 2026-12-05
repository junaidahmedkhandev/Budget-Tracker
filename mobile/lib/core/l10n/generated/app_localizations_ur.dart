// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Urdu (`ur`).
class AppLocalizationsUr extends AppLocalizations {
  AppLocalizationsUr([String locale = 'ur']) : super(locale);

  @override
  String get appName => 'بجٹ ٹریکر';

  @override
  String get navHome => 'ہوم';

  @override
  String get navTransactions => 'لین دین';

  @override
  String get navAdd => 'شامل کریں';

  @override
  String get navReports => 'رپورٹس';

  @override
  String get navMore => 'مزید';

  @override
  String get addTransactionTitle => 'لین دین شامل کریں';

  @override
  String get actionClose => 'بند کریں';

  @override
  String get emptyNothingHereYet => 'یہاں ابھی کچھ نہیں ہے';

  @override
  String get settingsLanguage => 'زبان';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageUrdu => 'اردو';

  @override
  String get settingsCrashReports => 'کریش رپورٹس بھیجیں';

  @override
  String get settingsCrashReportsDetail =>
      'اس سے مسائل حل کرنے میں مدد ملتی ہے۔ رپورٹس میں رقم، نام یا نوٹس کبھی شامل نہیں ہوتے۔';

  @override
  String get forcedUpdateTitle => 'اپ ڈیٹ ضروری ہے';

  @override
  String get forcedUpdateBody =>
      'یہ ورژن اب کام نہیں کرتا۔ ایپ استعمال کرتے رہنے کے لیے اسے اپ ڈیٹ کریں۔ آپ کا ڈیٹا اسی فون پر محفوظ رہتا ہے۔';

  @override
  String get forcedUpdateAction => 'اپ ڈیٹ کریں';

  @override
  String get forcedUpdateStoreUnavailable =>
      'اسٹور نہیں کھل سکا۔ ایپ کو Google Play سے اپ ڈیٹ کریں۔';

  @override
  String get actionRetry => 'دوبارہ کوشش کریں';

  @override
  String get actionCancel => 'منسوخ کریں';

  @override
  String get databaseErrorTitle => 'آپ کا ڈیٹا ابھی نہیں کھل سکا';

  @override
  String get databaseErrorBody =>
      'آپ کا ڈیٹا اب بھی اسی فون پر ہے۔ فون کے محفوظ اسٹوریج نے اسے نہیں کھولا، جو کبھی کبھی سسٹم اپ ڈیٹ کے بعد ہوتا ہے۔ دوبارہ کوشش کریں، یا فون ری اسٹارٹ کر کے ایپ دوبارہ کھولیں۔';

  @override
  String get databaseErrorRetryFailed => 'اب بھی نہیں کھل سکا۔';

  @override
  String get databaseErrorStartFresh => 'نئے سرے سے شروع کریں';

  @override
  String get databaseStartFreshTitle => 'نئے سرے سے شروع کریں؟';

  @override
  String get databaseStartFreshBody =>
      'ایپ آپ کا موجودہ ڈیٹا اسی فون پر الگ رکھ دے گی، اسے حذف کیے بغیر، اور خالی شروع ہو گی۔ پرانا ڈیٹا ایپ میں نظر نہیں آئے گا۔';

  @override
  String get databaseStartFreshConfirm => 'الگ رکھیں اور نئے سرے سے شروع کریں';

  @override
  String get amountHidden => 'رقم چھپی ہوئی ہے';

  @override
  String get keypadDelete => 'مٹائیں';

  @override
  String get keypadDecimal => 'اعشاریہ';

  @override
  String get keypadPlus => 'جمع';

  @override
  String get keypadMinus => 'منفی';

  @override
  String get keypadTimes => 'ضرب';

  @override
  String get keypadDivide => 'تقسیم';

  @override
  String get badgePending => 'زیر التوا';

  @override
  String get badgeAttachment => 'رسید منسلک ہے';

  @override
  String get budgetOver => 'بجٹ سے زیادہ';

  @override
  String get budgetPace => 'آج تک متوقع';

  @override
  String get stateLoading => 'لوڈ ہو رہا ہے';

  @override
  String get stateErrorRetry => 'دوبارہ کوشش کریں';

  @override
  String get syncSynced => 'محفوظ ہو گیا';

  @override
  String get syncSyncing => 'ہم آہنگ ہو رہا ہے';

  @override
  String get syncOffline => 'آف لائن';

  @override
  String get syncError => 'ہم آہنگی میں مسئلہ';

  @override
  String syncPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تبدیلیاں باقی ہیں',
      one: '1 تبدیلی باقی ہے',
    );
    return '$_temp0';
  }
}
