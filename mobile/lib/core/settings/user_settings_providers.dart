import 'package:kitaab/core/analytics/analytics_providers.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/design_system/money_display.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/consent_log.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings.dart';
import 'package:kitaab/core/settings/user_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'user_settings_providers.g.dart';

/// The install's local owner ID (`SettingsKeys.localOwnerId`), which
/// `LocalData.prepare` makes before the first frame.
@Riverpod(keepAlive: true)
String localOwnerId(Ref ref) =>
    ref.watch(initialSettingsProvider)[SettingsKeys.localOwnerId] ??
    (throw StateError('LocalData.prepare makes the local owner ID first.'));

/// The settings row as read before the first frame, or null when there is
/// none yet. The app overrides it at startup.
@Riverpod(keepAlive: true)
UserSettings? initialUserSettings(Ref ref) => null;

@Riverpod(keepAlive: true)
UserSettingsRepository userSettingsRepository(Ref ref) =>
    UserSettingsRepository(ref.watch(appDatabaseProvider));

@Riverpod(keepAlive: true)
ConsentLog consentLog(Ref ref) => ConsentLog(ref.watch(appDatabaseProvider));

/// The user's settings. Null until the first change creates the row; readers
/// use the defaults then (the language falls back to the phone's).
///
/// A change shows at once and is then written with its queue entry.
@Riverpod(keepAlive: true)
class UserSettingsController extends _$UserSettingsController {
  @override
  UserSettings? build() => ref.read(initialUserSettingsProvider);

  /// [code] is `en` or `ur`. A change is PLAN §14.3's `settings_changed`
  /// (sent only with analytics consent).
  Future<void> setLanguage(String code) async {
    final before = state?.language;
    await _change((settings) => settings.copyWith(language: code));
    if (before != code) {
      await ref.read(analyticsProvider).languageChanged(code);
    }
  }

  Future<void> setNumberGrouping(DigitGrouping grouping) async {
    final before =
        (state ?? UserSettings.defaults(ref.read(localOwnerIdProvider)))
            .numberGrouping;
    await _change((settings) => settings.copyWith(numberGrouping: grouping));
    if (before != grouping) {
      await ref.read(analyticsProvider).numberGroupingChanged(grouping);
    }
  }

  /// Counts the changes, so only the latest write's result replaces the
  /// state: an earlier one finishing later would undo a newer change.
  var _changes = 0;

  Future<void> _change(UserSettings Function(UserSettings) change) async {
    final ownerId = ref.read(localOwnerIdProvider);
    final number = ++_changes;
    state = change(state ?? UserSettings.defaults(ownerId));
    final saved = await ref
        .read(userSettingsRepositoryProvider)
        .update(ownerId, change);
    if (number == _changes && ref.mounted) {
      state = saved;
    }
  }
}

/// How amounts in [currency] are shown (PLAN §6.2), from the user's
/// settings: the one place screens get their `MoneyFormatOptions`.
@riverpod
MoneyFormatOptions moneyFormatOptions(Ref ref, Currency currency) {
  final settings =
      ref.watch(userSettingsControllerProvider) ??
      UserSettings.defaults(ref.watch(localOwnerIdProvider));
  return moneyFormatOptionsFor(currency, settings);
}

/// [moneyFormatOptionsProvider]'s rule.
MoneyFormatOptions moneyFormatOptionsFor(
  Currency currency,
  UserSettings settings,
) => MoneyFormatOptions(
  grouping: settings.numberGrouping,
  symbol: switch (settings.currencyDisplay) {
    CurrencyDisplay.rs => null,
    CurrencyDisplay.code => currency.code,
    CurrencyDisplay.symbol => currency.code == 'PKR' ? '₨' : null,
  },
  decimals:
      settings.decimalsByCurrency[currency.code] ??
      defaultShowsDecimals(currency),
);
