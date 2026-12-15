import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/account/presentation/sign_in_screen.dart';
import 'package:kitaab/features/app_start/presentation/set_aside_data_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/fake_set_aside_data.dart';

/// The database recovery inside the running app (2C plan §2.3): the
/// set-aside data from Settings, and where "Set aside and sign in" opens.
void main() {
  final setAsideRow = find.byKey(const Key('settings.setAside'));
  final file = SetAsideFile(
    file: 'kitaab.db.set-aside-20261201T093000-0a1b2c3d',
    reason: SetAsideReason.startFresh,
    at: DateTime.utc(2026, 12, 1, 9, 30),
    bytes: 2 * 1024 * 1024,
    hasKey: true,
  );

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  String location(AccountApp app) => app.container
      .read(appRouterProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  group('Settings › Set-aside data', () {
    testWidgets('has no row while nothing is set aside', (tester) async {
      final app = await pumpAccountApp(tester);
      await app.go(tester, Routes.settings);

      expect(find.byKey(const Key('settings.account')), findsOneWidget);
      expect(setAsideRow, findsNothing);
    });

    testWidgets('lists what is set aside, and the row goes once the last '
        'file is deleted', (tester) async {
      final data = FakeSetAsideData([file]);
      final app = await pumpAccountApp(tester, setAside: data);
      await app.go(tester, Routes.settings);

      await tapKey(tester, 'settings.setAside');
      expect(find.byType(SetAsideDataScreen), findsOneWidget);
      expect(find.byKey(const Key('setAside.0')), findsOneWidget);

      await tapKey(tester, 'setAside.0.delete');
      await tapKey(tester, 'setAside.confirmDelete');
      expect(data.deletedFiles, [file.file]);
      expect(find.byKey(const Key('setAside.empty')), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(location(app), Routes.settings);
      expect(setAsideRow, findsNothing);
    });

    testWidgets('restore asks first, then hands the file over', (tester) async {
      final data = FakeSetAsideData([file]);
      final app = await pumpAccountApp(tester, setAside: data);
      await app.go(tester, Routes.setAsideData);

      await tapKey(tester, 'setAside.0.restore');
      await tapKey(tester, 'setAside.cancel');
      expect(data.restored, isEmpty);

      await tapKey(tester, 'setAside.0.restore');
      await tapKey(tester, 'setAside.confirmRestore');
      expect(data.restored, [file.file]);
    });

    testWidgets('a listing that fails shows no row', (tester) async {
      final data = FakeSetAsideData([file])..failure = Exception('damaged');
      final app = await pumpAccountApp(tester, setAside: data);
      await app.go(tester, Routes.settings);

      expect(setAsideRow, findsNothing);
    });

    testWidgets('in Urdu, right to left', (tester) async {
      final app = await pumpAccountApp(
        tester,
        setAside: FakeSetAsideData([file]),
        settings: {SettingsKeys.language: 'ur'},
      );
      await app.go(tester, Routes.settings);

      expect(find.text('الگ رکھا گیا ڈیٹا'), findsOneWidget);
      expect(Directionality.of(tester.element(setAsideRow)), TextDirection.rtl);
      await tapKey(tester, 'settings.setAside');
      expect(
        Directionality.of(tester.element(find.byKey(const Key('setAside.0')))),
        TextDirection.rtl,
      );
    });
  });

  group('after "Set aside and sign in"', () {
    Future<AccountApp> pumpAt(WidgetTester tester, {bool signedIn = false}) =>
        pumpAccountApp(
          tester,
          signedIn: signedIn,
          overrides: [
            launchLocationProvider.overrideWithValue(Routes.restoreFromAccount),
          ],
        );

    testWidgets('the app opens there; signed out, Sign in opens on top and '
        'Not now goes home', (tester) async {
      final app = await pumpAt(tester);

      expect(location(app), Routes.restoreFromAccount);
      expect(
        find.byKey(const Key('restoreFromAccount.signedOut')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('restoreFromAccount.continue')),
        findsNothing,
      );

      await tapKey(tester, 'restoreFromAccount.signIn');
      expect(find.byType(SignInScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(location(app), Routes.restoreFromAccount);

      await tapKey(tester, 'restoreFromAccount.notNow');
      expect(location(app), Routes.home);
    });

    testWidgets(
      'signed in, it says books cannot come back yet and where the data '
      'is, and Continue goes home',
      (tester) async {
        final app = await pumpAt(tester, signedIn: true);

        expect(
          find.byKey(const Key('restoreFromAccount.signedIn')),
          findsOneWidget,
        );
        expect(
          find.textContaining("Books can't come back from your account yet"),
          findsOneWidget,
        );
        expect(
          find.textContaining('under Settings › Set-aside data'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('restoreFromAccount.signIn')),
          findsNothing,
        );

        await tapKey(tester, 'restoreFromAccount.continue');
        expect(location(app), Routes.home);
      },
    );

    testWidgets('in Urdu, right to left', (tester) async {
      final app = await pumpAccountApp(
        tester,
        settings: {SettingsKeys.language: 'ur'},
      );
      await app.go(tester, Routes.restoreFromAccount);

      final body = find.byKey(const Key('restoreFromAccount.signedOut'));
      expect(Directionality.of(tester.element(body)), TextDirection.rtl);
    });

    testWidgets('a normal start opens Home', (tester) async {
      final app = await pumpAccountApp(tester);

      expect(location(app), Routes.home);
    });
  });

  test('no text of the flow promises books from the account before sync, in '
      'English or Urdu, and the screen names where the set-aside data is', () {
    for (final (locale, notYet) in [
      ('en', "can't come back from"),
      ('ur', 'ابھی'),
    ]) {
      final l10n = lookupAppLocalizations(Locale(locale));
      final path = locale == 'en'
          ? '${l10n.settingsTitle} › ${l10n.setAsideTitle}'
          : '${l10n.settingsTitle}، پھر ${l10n.setAsideTitle}';
      for (final text in [
        l10n.signInToRestoreBody,
        l10n.restoreFromAccountBody,
        l10n.restoreFromAccountSignedIn,
      ]) {
        expect(text, contains(notYet), reason: '$locale: $text');
      }
      for (final text in [
        l10n.restoreFromAccountBody,
        l10n.restoreFromAccountSignedIn,
      ]) {
        expect(text, contains(path), reason: '$locale: $text');
      }
      expect(l10n.restoreFromAccountTitle, isNot(contains('account')));
    }
  });
}
