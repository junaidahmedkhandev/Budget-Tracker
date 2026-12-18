import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';

import '../../helpers/test_app.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const pkr = Currency(code: 'PKR', exponent: 2, symbol: 'Rs', name: 'Rupee');
  const usd = Currency(code: 'USD', exponent: 2, symbol: r'$', name: 'Dollar');
  const jpy = Currency(code: 'JPY', exponent: 0, symbol: '¥', name: 'Yen');

  TestWidgetsFlutterBinding.ensureInitialized();

  group('the local owner ID', () {
    test('comes from the settings startup read', () {
      final container = createTestContainer();

      expect(container.read(localOwnerIdProvider), testLocalOwnerId);
    });

    test('is a state error when startup did not make one', () {
      final container = ProviderContainer(
        overrides: [initialSettingsProvider.overrideWithValue(const {})],
      );
      addTearDown(container.dispose);

      expect(
        () => container.read(localOwnerIdProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => e.exception,
            'exception',
            isStateError,
          ),
        ),
      );
    });
  });

  group('the settings controller', () {
    test('is null until the first change, then holds the saved row', () async {
      final container = createTestContainer();
      final db = container.read(appDatabaseProvider);
      expect(container.read(userSettingsControllerProvider), isNull);

      await container
          .read(userSettingsControllerProvider.notifier)
          .setNumberGrouping(DigitGrouping.southAsian);

      final state = container.read(userSettingsControllerProvider);
      expect(state?.numberGrouping, DigitGrouping.southAsian);
      expect(state?.userId, testLocalOwnerId);
      final row = (await db.select(db.userSettingsRows).get()).single;
      expect(row.numberGrouping, 'south_asian');
      expect(await db.select(db.syncQueue).get(), hasLength(1));
    });

    test('shows a change at once, before it is written', () async {
      final container = createTestContainer();

      final write = container
          .read(userSettingsControllerProvider.notifier)
          .setLanguage('ur');
      expect(container.read(userSettingsControllerProvider)?.language, 'ur');
      await write;
    });

    test('two changes in a row both stay', () async {
      final container = createTestContainer();
      final controller = container.read(
        userSettingsControllerProvider.notifier,
      );

      await Future.wait([
        controller.setLanguage('ur'),
        controller.setNumberGrouping(DigitGrouping.southAsian),
      ]);

      final state = container.read(userSettingsControllerProvider);
      expect(state?.language, 'ur');
      expect(state?.numberGrouping, DigitGrouping.southAsian);
      final db = container.read(appDatabaseProvider);
      final row = (await db.select(db.userSettingsRows).get()).single;
      expect((row.language, row.numberGrouping), ('ur', 'south_asian'));
    });

    test('starts from the row startup read', () {
      final container = createTestContainer(language: 'ur');

      expect(container.read(userSettingsControllerProvider)?.language, 'ur');
    });
  });

  group('money format options', () {
    UserSettings settings({
      DigitGrouping grouping = DigitGrouping.international,
      CurrencyDisplay display = CurrencyDisplay.rs,
      Map<String, bool> decimals = const {},
    }) => UserSettings(
      id: 'id-1',
      userId: testLocalOwnerId,
      numberGrouping: grouping,
      currencyDisplay: display,
      decimalsByCurrency: decimals,
    );

    test('the defaults: international, the table symbol, PKR without '
        'decimals', () {
      final defaults = settings();

      final forPkr = moneyFormatOptionsFor(pkr, defaults);
      expect(forPkr.grouping, DigitGrouping.international);
      expect(forPkr.symbol, isNull);
      expect(forPkr.decimals, isFalse);
      expect(moneyFormatOptionsFor(usd, defaults).decimals, isTrue);
      expect(moneyFormatOptionsFor(jpy, defaults).decimals, isFalse);
    });

    test('the grouping follows the setting', () {
      expect(
        moneyFormatOptionsFor(
          pkr,
          settings(grouping: DigitGrouping.southAsian),
        ).grouping,
        DigitGrouping.southAsian,
      );
    });

    test('the currency display: Rs, the code, or the rupee sign for '
        'PKR', () {
      String? symbol(Currency currency, CurrencyDisplay display) =>
          moneyFormatOptionsFor(currency, settings(display: display)).symbol;

      expect(symbol(pkr, CurrencyDisplay.rs), isNull);
      expect(symbol(pkr, CurrencyDisplay.code), 'PKR');
      expect(symbol(pkr, CurrencyDisplay.symbol), '₨');
      expect(symbol(usd, CurrencyDisplay.code), 'USD');
      expect(symbol(usd, CurrencyDisplay.symbol), isNull);
    });

    test('decimals per currency override the default', () {
      final chosen = settings(decimals: {'PKR': true, 'USD': false});

      expect(moneyFormatOptionsFor(pkr, chosen).decimals, isTrue);
      expect(moneyFormatOptionsFor(usd, chosen).decimals, isFalse);
    });

    test('the provider follows the settings as they change', () async {
      final container = createTestContainer();
      expect(
        container.read(moneyFormatOptionsProvider(pkr)).grouping,
        DigitGrouping.international,
      );

      await container
          .read(userSettingsControllerProvider.notifier)
          .setNumberGrouping(DigitGrouping.southAsian);

      expect(
        container.read(moneyFormatOptionsProvider(pkr)).grouping,
        DigitGrouping.southAsian,
      );
    });
  });
}
