import 'package:flutter/widgets.dart' show BuildContext, Locale, WidgetsBinding;
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_locale.g.dart';

/// The languages the app ships (F34): English and Urdu (right to left).
abstract final class AppLocales {
  static const english = Locale('en');
  static const urdu = Locale('ur');
  static const List<Locale> supported = [english, urdu];

  /// Urdu when the phone's language is Urdu, otherwise English.
  static Locale fromDevice(Locale device) =>
      device.languageCode == urdu.languageCode ? urdu : english;
}

/// The language the app shows. Changing it applies immediately (PLAN §13).
@Riverpod(keepAlive: true)
class AppLocale extends _$AppLocale {
  @override
  Locale build() =>
      AppLocales.fromDevice(WidgetsBinding.instance.platformDispatcher.locale);

  void select(Locale locale) {
    if (!AppLocales.supported.contains(locale)) {
      throw ArgumentError.value(locale, 'locale', 'is not supported');
    }
    state = locale;
  }
}

extension AppLocalizationsContext on BuildContext {
  /// The strings for the current language.
  AppLocalizations get l10n => AppLocalizations.of(this);
}
