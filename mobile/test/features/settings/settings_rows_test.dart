import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/analytics/analytics_consent.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/test_app.dart';

/// Settings' Number format row and "Help improve the app" switch (PLAN §11.2,
/// SPEC F1): the same choices as onboarding's steps 3 and 7.
void main() {
  Finder key(String name) => find.byKey(Key(name));

  Future<void> tapKey(WidgetTester tester, String name) async {
    await tester.ensureVisible(key(name));
    await tester.tap(key(name));
    await tester.pumpAndSettle();
  }

  Future<AccountApp> openSettings(WidgetTester tester) async {
    final app = await pumpAccountApp(tester);
    await app.go(tester, Routes.settings);
    return app;
  }

  group('number format', () {
    testWidgets('shows the current grouping and changes it', (tester) async {
      final app = await openSettings(tester);
      expect(
        find.descendant(
          of: key('settings.numberFormat'),
          matching: find.text('International'),
        ),
        findsOneWidget,
      );

      await tapKey(tester, 'settings.numberFormat');
      expect(find.text('Rs\u00a012,34,567'), findsOneWidget);
      expect(find.text('Rs\u00a01,234,567'), findsOneWidget);
      await tapKey(tester, 'grouping.southAsian');

      expect(
        app.container.read(userSettingsControllerProvider)?.numberGrouping,
        DigitGrouping.southAsian,
      );
      expect(
        find.descendant(
          of: key('settings.numberFormat'),
          matching: find.text('Lakh and crore'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('choosing the current grouping writes nothing', (tester) async {
      final app = await openSettings(tester);
      final db = app.container.read(appDatabaseProvider);
      final before = (await tester.runAsync(
        () => db.select(db.syncQueue).get(),
      ))!;

      await tapKey(tester, 'settings.numberFormat');
      await tapKey(tester, 'grouping.international');

      final after = (await tester.runAsync(
        () => db.select(db.syncQueue).get(),
      ))!;
      expect(after, hasLength(before.length));
    });
  });

  group('help improve the app', () {
    testWidgets('is off until chosen', (tester) async {
      await openSettings(tester);

      final tile = tester.widget<SwitchListTile>(
        find.descendant(
          of: key('settings.shareUsage'),
          matching: find.byType(SwitchListTile),
        ),
      );
      expect(tile.value, isFalse);
    });

    testWidgets('each change, on and off, appends exactly one record', (
      tester,
    ) async {
      final app = await openSettings(tester);
      final db = app.container.read(appDatabaseProvider);

      const changes = [true, false, true];
      for (final (index, granted) in changes.indexed) {
        await tapKey(tester, 'settings.shareUsage');

        expect(app.container.read(analyticsConsentProvider), granted);
        final records = (await tester.runAsync(
          () => db.select(db.consentRecords).get(),
        ))!;
        expect(records, hasLength(index + 1));
        expect(records.where((r) => r.granted == granted), isNotEmpty);
        final saved = (await tester.runAsync(
          () => app.container.read(localSettingsStoreProvider).readAll(),
        ))!;
        expect(saved[SettingsKeys.analytics], '$granted');
      }

      final records = (await tester.runAsync(
        () => db.select(db.consentRecords).get(),
      ))!;
      expect(records, hasLength(3));
      expect(records.every((r) => r.feature == 'analytics'), isTrue);
      expect(records.every((r) => r.policyVersion == 'draft-2026-12'), isTrue);
      expect(records.every((r) => r.userId == testLocalOwnerId), isTrue);
      expect(records.where((r) => r.granted), hasLength(2));
    });
  });
}
