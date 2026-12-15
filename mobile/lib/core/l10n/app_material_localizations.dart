import 'package:intl/intl.dart' as intl;
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Every `MaterialApp`'s `localizationsDelegates`: the app's strings, then
/// Material's own with [_CloseLabels]. The first delegate of a type wins.
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates = [
  AppLocalizations.delegate,
  _AppMaterialLocalizationsDelegate(),
  ...GlobalMaterialLocalizations.delegates,
];

/// What a screen reader says for the area behind a sheet or a dialog, and
/// for a sheet's handle: Material's own word for closing. Material says
/// "Scrim" and "Dismiss" there ("اسکریم" and "برخاست کریں"), which tell the
/// user nothing (the owner's decision, stop C2).
mixin _CloseLabels on GlobalMaterialLocalizations {
  @override
  String get scrimLabel => closeButtonTooltip;

  @override
  String get modalBarrierDismissLabel => closeButtonTooltip;

  @override
  String scrimOnTapHint(String modalRouteContentName) => closeButtonTooltip;
}

final class _English extends MaterialLocalizationEn with _CloseLabels {
  new()
    : super(
        fullYearFormat: intl.DateFormat.y('en'),
        compactDateFormat: intl.DateFormat.yMd('en'),
        shortDateFormat: intl.DateFormat.yMMMd('en'),
        mediumDateFormat: intl.DateFormat.MMMEd('en'),
        longDateFormat: intl.DateFormat.yMMMMEEEEd('en'),
        yearMonthFormat: intl.DateFormat.yMMMM('en'),
        shortMonthDayFormat: intl.DateFormat.MMMd('en'),
        decimalFormat: intl.NumberFormat.decimalPattern('en'),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', 'en'),
      );
}

final class _Urdu extends MaterialLocalizationUr with _CloseLabels {
  new()
    : super(
        fullYearFormat: intl.DateFormat.y('ur'),
        compactDateFormat: intl.DateFormat.yMd('ur'),
        shortDateFormat: intl.DateFormat.yMMMd('ur'),
        mediumDateFormat: intl.DateFormat.MMMEd('ur'),
        longDateFormat: intl.DateFormat.yMMMMEEEEd('ur'),
        yearMonthFormat: intl.DateFormat.yMMMM('ur'),
        shortMonthDayFormat: intl.DateFormat.MMMd('ur'),
        decimalFormat: intl.NumberFormat.decimalPattern('ur'),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', 'ur'),
      );
}

final class _AppMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const new();

  @override
  bool isSupported(Locale locale) => AppLocales.supported.contains(locale);

  /// Material's own load comes first: it loads intl's date formats.
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      GlobalMaterialLocalizations.delegate
          .load(locale)
          .then((_) => locale == AppLocales.urdu ? _Urdu() : _English());

  @override
  bool shouldReload(_AppMaterialLocalizationsDelegate old) => false;
}
