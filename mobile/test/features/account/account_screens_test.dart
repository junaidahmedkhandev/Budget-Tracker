import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/test_app.dart';

/// Settings › Account, Sessions, Sign out, the verify banner and the
/// language sent to the account (2C plan §2).
void main() {
  const email = 'someone@example.com';
  const otherSession = '7d1f2e3c-4b5a-4c6d-9e8f-0a1b2c3d4e5f';

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Finder tileText(String key, String text) => find.descendant(
    of: find.byKey(Key(key)),
    matching: find.textContaining(text),
  );

  group('Settings', () {
    testWidgets('More opens Settings, then Account', (tester) async {
      await pumpAccountApp(tester);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'more.settings');
      expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
      expect(tileText('settings.account', 'Not signed in'), findsOneWidget);

      await tapKey(tester, 'settings.account');
      expect(find.widgetWithText(AppBar, 'Account'), findsOneWidget);
    });

    testWidgets('has the language and crash reports, not More (stop C, F7)', (
      tester,
    ) async {
      await pumpAccountApp(tester);
      const rows = ['settings.language', 'settings.crashReports'];

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Language'), findsNothing);
      expect(find.text('Send crash reports'), findsNothing);

      await tapKey(tester, 'more.settings');
      for (final row in rows) {
        expect(find.byKey(Key(row)), findsOneWidget);
      }
      await tapKey(tester, 'settings.language');
      await tapKey(tester, 'language.ur');
      expect(find.widgetWithText(AppBar, 'سیٹنگز'), findsOneWidget);
    });

    test('the screens use the labels the emails name', () {
      // The emails tell the user where to go ("Settings, then Account",
      // "Forgot password"), so those words must be the screens' own.
      String template(String language) => File(
        '../backend/src/Kitaab.Infrastructure/Email/Templates/$language.json',
      ).readAsStringSync();
      final en = lookupAppLocalizations(const Locale('en'));
      final ur = lookupAppLocalizations(const Locale('ur'));

      expect(
        template('en'),
        contains('${en.settingsTitle}, then ${en.settingsAccount}'),
      );
      expect(template('en'), contains(en.actionForgotPassword));
      expect(
        template('ur'),
        contains('${ur.settingsTitle}، پھر ${ur.settingsAccount}'),
      );
      expect(template('ur'), contains(ur.actionForgotPassword));
    });
  });

  group('Account', () {
    testWidgets('signed out offers Sign in and Create account', (tester) async {
      final app = await pumpAccountApp(tester);
      await app.go(tester, Routes.account);

      expect(find.text("You're not signed in on this phone."), findsOne);
      await tapKey(tester, 'account.create');
      expect(find.byKey(const Key('createAccount.email')), findsOneWidget);
    });

    testWidgets('a verified password account', (tester) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      await app.go(tester, Routes.account);

      expect(tileText('account.email', email), findsOneWidget);
      expect(tileText('account.email', 'Confirmed'), findsOneWidget);
      expect(tileText('account.password', 'Set'), findsOneWidget);
      expect(tileText('account.google', 'Not added'), findsOneWidget);
      expect(find.byKey(const Key('accountNotice.verify')), findsNothing);
    });

    testWidgets('a Google-only account names its Google address', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(
          hasPassword: false,
          providers: [
            {
              'provider': 'google',
              'displayName': 'someone@gmail.com',
              'inboxProven': true,
            },
          ],
        ),
      );
      await app.go(tester, Routes.account);

      expect(tileText('account.password', 'Not set'), findsOneWidget);
      expect(tileText('account.google', 'someone@gmail.com'), findsOneWidget);
    });

    testWidgets('an unconfirmed account shows the verify banner', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(emailVerified: false),
      );
      await app.go(tester, Routes.account);

      expect(tileText('account.email', 'Not confirmed yet'), findsOneWidget);
      expect(find.byKey(const Key('accountNotice.verify')), findsOneWidget);
      expect(
        find.textContaining('anyone who can open that inbox'),
        findsOneWidget,
      );

      await tapKey(tester, 'accountNotice.resend');
      expect(app.to('/v1/auth/email/resend').single.data, {'email': email});
      expect(
        find.text(
          'If the address still needs confirming, a new link is on its way.',
        ),
        findsOneWidget,
      );
    });

    for (final (state, me) in [
      ('a confirmed password account', meJson()),
      ('an unconfirmed account', meJson(emailVerified: false)),
      (
        'a Google-only account',
        meJson(
          hasPassword: false,
          providers: [
            {
              'provider': 'google',
              'displayName': 'someone@gmail.com',
              'inboxProven': true,
            },
          ],
        ),
      ),
    ]) {
      testWidgets('$state has a row to paste a link (stop C, F6)', (
        tester,
      ) async {
        final app = await pumpAccountApp(tester, signedIn: true, me: me);
        await app.go(tester, Routes.account);

        await tapKey(tester, 'account.pasteLink');

        expect(find.byKey(const Key('pasteLink.field')), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('account.pasteLink')), findsOneWidget);
      });
    }

    testWidgets('Home shows the verify banner too, and paste opens', (
      tester,
    ) async {
      await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(emailVerified: false),
      );

      expect(find.byKey(const Key('accountNotice.verify')), findsOneWidget);
      await tapKey(tester, 'accountNotice.paste');
      expect(find.byKey(const Key('pasteLink.field')), findsOneWidget);
    });

    testWidgets('offline, shows the cached account', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        settings: cachedProfile(meJson(email: 'cached@example.com')),
        respond: (request) => request.path == '/v1/me'
            ? throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              )
            : null,
      );
      await app.go(tester, Routes.account);

      expect(tileText('account.email', 'cached@example.com'), findsOneWidget);
    });

    testWidgets("ignores another account's cache", (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        settings: cachedProfile(
          meJson(
            id: '0190a1b2-c3d4-7e5f-8a9b-ffffffffffff',
            email: 'other@example.com',
          ),
        ),
        respond: (request) => request.path == '/v1/me'
            ? problemBody(503, 'service_maintenance')
            : null,
      );
      await app.go(tester, Routes.account);

      expect(find.textContaining('other@example.com'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('Sign out asks, then signs out and forgets the account', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      await app.go(tester, Routes.account);

      await tapKey(tester, 'account.signOut');
      expect(find.text('Sign out of this phone?'), findsOneWidget);
      await tapKey(tester, 'account.signOut.confirm');

      expect(app.to('/v1/auth/logout'), hasLength(1));
      expect(app.container.read(authStatusProvider), isA<SignedOut>());
      expect(app.container.read(accountProfileProvider), isNull);
      expect(find.text('Signed out'), findsOneWidget);
      expect(find.text("You're not signed in on this phone."), findsOne);
      final stored = (await app.container
          .read(localSettingsStoreProvider)
          .readAll())[SettingsKeys.accountProfile];
      expect(stored, isNull);
    });

    testWidgets('a cancelled sign-out changes nothing', (tester) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      await app.go(tester, Routes.account);

      await tapKey(tester, 'account.signOut');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(app.to('/v1/auth/logout'), isEmpty);
      expect(app.container.read(authStatusProvider), isA<SignedIn>());
    });
  });

  group('Sessions', () {
    Map<String, Object?> session(
      String id, {
      required bool current,
      String name = 'Redmi Note 11',
      String lastSeen = '2026-12-13T09:00:00Z',
    }) => {
      'id': id,
      'deviceName': name,
      'platform': 'android',
      'appVersion': '1.4.0',
      'createdAt': '2026-12-01T09:00:00Z',
      'lastSeenAt': lastSeen,
      'current': current,
    };

    Future<AccountApp> openSessions(
      WidgetTester tester, {
      Map<String, String> settings = const {},
    }) async {
      final app = await pumpAccountApp(
        tester,
        settings: settings,
        signedIn: true,
        respond: (request) =>
            request.path == '/v1/sessions' && request.method == 'GET'
            ? FakeHttpAdapter.json([
                session(otherSession, current: false, name: 'Pixel 8'),
                session(testDeviceId, current: true),
              ])
            : null,
      );
      await app.go(tester, Routes.sessions);
      return app;
    }

    for (final (language, icon) in [
      ('en', LucideIcons.arrow_left),
      ('ur', LucideIcons.arrow_right),
    ]) {
      testWidgets('the back button is a Lucide arrow ($language)', (
        tester,
      ) async {
        await openSessions(tester, settings: {SettingsKeys.language: language});

        expect(
          find.descendant(
            of: find.byType(BackButton),
            matching: find.byIcon(icon),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('lists this device first, without a sign-out', (tester) async {
      await openSessions(tester);

      final rows = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((tile) => tile.key)
          .toList();
      expect(rows.first, const Key('sessions.$testDeviceId'));
      expect(find.textContaining('This device'), findsOneWidget);
      expect(
        find.byKey(const Key('sessions.$testDeviceId.signOut')),
        findsNothing,
      );
      expect(find.textContaining('\u2068Pixel 8\u2069'), findsWidgets);
    });

    testWidgets('signs out one other device after asking', (tester) async {
      final app = await openSessions(tester);

      await tapKey(tester, 'sessions.$otherSession.signOut');
      await tapKey(tester, 'sessions.confirm');

      final revoke = app.requests.singleWhere(
        (r) => r.method == 'DELETE' && r.path == '/v1/sessions/$otherSession',
      );
      expect(revoke, isNotNull);
      expect(app.container.read(authStatusProvider), isA<SignedIn>());
    });

    testWidgets('signs out every other device after asking', (tester) async {
      final app = await openSessions(tester);

      await tapKey(tester, 'sessions.signOutOthers');
      expect(find.text('Sign out all other devices?'), findsOneWidget);
      await tapKey(tester, 'sessions.confirm');

      expect(
        app.requests.where(
          (r) => r.method == 'DELETE' && r.path == '/v1/sessions',
        ),
        hasLength(1),
      );
    });
  });

  group('the language', () {
    testWidgets('a change while signed in goes to the account', (tester) async {
      final app = await pumpAccountApp(tester, signedIn: true);

      app.container.read(appLocaleProvider.notifier).select(AppLocales.urdu);
      await tester.pumpAndSettle();

      final patch = app.requests.singleWhere(
        (r) => r.method == 'PATCH' && r.path == '/v1/me',
      );
      expect(patch.data, {'locale': 'ur'});
    });

    testWidgets('offline, it waits for the next refresh', (tester) async {
      var online = false;
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: (request) => request.method == 'PATCH' && !online
            ? throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              )
            : null,
      );

      app.container.read(appLocaleProvider.notifier).select(AppLocales.urdu);
      await tester.pumpAndSettle();
      expect(
        (await app.container
            .read(localSettingsStoreProvider)
            .readAll())[SettingsKeys.accountLocalePending],
        'ur',
      );

      online = true;
      unawaited(app.container.read(accountProfileProvider.notifier).refresh());
      await tester.pumpAndSettle();

      final patches = app.requests.where((r) => r.method == 'PATCH');
      expect(patches, hasLength(2));
      expect(
        (await app.container
            .read(localSettingsStoreProvider)
            .readAll())[SettingsKeys.accountLocalePending],
        isNull,
      );
    });

    testWidgets('signed out, nothing is sent', (tester) async {
      final app = await pumpAccountApp(tester);

      app.container.read(appLocaleProvider.notifier).select(AppLocales.urdu);
      await tester.pumpAndSettle();

      expect(app.requests.where((r) => r.method == 'PATCH'), isEmpty);
    });
  });
}
