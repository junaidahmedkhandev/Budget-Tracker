import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/account/presentation/sign_in_screen.dart';
import 'package:kitaab/features/app_start/presentation/set_aside_data_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/fake_set_aside_data.dart';

/// The database recovery inside the running app (2C plan §2.3): the
/// set-aside data from Settings, and where "Sign in to restore" opens.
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

  group('after "Sign in to restore"', () {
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

    testWidgets('signed in, it promises nothing before sync and Continue goes '
        'home', (tester) async {
      final app = await pumpAt(tester, signedIn: true);

      expect(
        find.byKey(const Key('restoreFromAccount.signedIn')),
        findsOneWidget,
      );
      expect(find.textContaining('sync arrives in an update'), findsOneWidget);
      expect(find.byKey(const Key('restoreFromAccount.signIn')), findsNothing);

      await tapKey(tester, 'restoreFromAccount.continue');
      expect(location(app), Routes.home);
    });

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
}
