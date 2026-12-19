import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/guest_allow_list.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:material_ui/material_ui.dart' hide Stack;

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/auth_stack.dart';
import '../../helpers/test_app.dart';

/// Guest mode (PLAN §19 Phase 2 item 6): the "Not backed up" indicator, and
/// a guest's calls limited to the public ones.
void main() {
  Finder key(String name) => find.byKey(Key(name));

  Future<void> tapKey(WidgetTester tester, String name) async {
    await tester.ensureVisible(key(name).first);
    await tester.tap(key(name).first);
    await tester.pumpAndSettle();
  }

  group('the indicator', () {
    testWidgets('is in the header of every tab while signed out', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester);

      for (final tab in [
        Routes.home,
        Routes.transactions,
        Routes.reports,
        Routes.more,
      ]) {
        await app.go(tester, tab);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Not backed up'),
          ),
          findsOneWidget,
          reason: tab,
        );
      }
    });

    testWidgets('is gone when signed in', (tester) async {
      await pumpAccountApp(tester, signedIn: true);

      expect(key('guest.indicator'), findsNothing);
    });

    testWidgets('explains, and backs up with Create account or Sign in', (
      tester,
    ) async {
      await pumpAccountApp(tester);

      await tapKey(tester, 'guest.indicator');
      expect(find.text('Your data is only on this phone'), findsOneWidget);
      await tapKey(tester, 'guest.createAccount');
      expect(key('createAccount.email'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'guest.indicator');
      await tapKey(tester, 'guest.signIn');
      expect(key('signIn.email'), findsOneWidget);
    });

    testWidgets('is right to left in Urdu', (tester) async {
      await pumpAccountApp(tester, language: 'ur');

      expect(find.text('بیک اپ نہیں ہوا'), findsOneWidget);
      expect(
        Directionality.of(tester.element(key('guest.indicator'))),
        TextDirection.rtl,
      );
    });
  });

  group('the allow-list', () {
    late Stack stack;
    late Dio dio;

    setUp(() {
      stack = Stack((_) => FakeHttpAdapter.empty(204));
      dio = stack.dio
        ..interceptors.insert(
          0,
          GuestAllowListInterceptor(session: () => stack.session),
        );
    });

    test('a guest call that is not public never leaves the phone', () async {
      await expectLater(
        dio.get<void>('/v1/entitlements'),
        throwsA(
          isA<DioException>().having(
            (e) => ApiProblem.fromDio(e).code,
            'code',
            GuestAllowListInterceptor.guestCallRefused,
          ),
        ),
      );
      expect(stack.adapter.requests, isEmpty);
    });

    test('public calls go out: the config and the sign-in calls', () async {
      final public = Options(extra: const {authSkipExtra: true});
      await dio.get<void>('/v1/config', options: public);
      await dio.post<void>('/v1/auth/login', options: public);

      expect(stack.adapter.requests.map((r) => r.path), [
        '/v1/config',
        '/v1/auth/login',
      ]);
    });

    test('signed in, every call goes out', () async {
      await stack.session.start(tokenPair(now: DateTime.now().toUtc()));

      await dio.get<void>('/v1/entitlements');

      expect(stack.to('/v1/entitlements'), hasLength(1));
    });
  });

  testWidgets("a guest's whole run sends only GET /v1/config", (tester) async {
    final app = await pumpAccountApp(tester, onboarded: false);
    // What startup does after the first frame (PLAN §3.4): the config call.
    var configured = false;
    unawaited(
      app.container
          .read(forcedUpdateProvider.notifier)
          .refresh()
          .then((_) => configured = true),
    );
    for (var i = 0; i < 100 && !configured; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(configured, isTrue);

    // Onboarding as a guest, every step.
    for (var step = 0; step < 4; step++) {
      await tapKey(tester, 'onboarding.continue');
    }
    await tapKey(tester, 'onboarding.consent.no');
    // The tabs, Settings and its rows, and a change of language.
    for (final location in [
      Routes.transactions,
      Routes.reports,
      Routes.more,
      Routes.settings,
      Routes.home,
    ]) {
      await app.go(tester, location);
    }
    await app.go(tester, Routes.settings);
    await tapKey(tester, 'settings.language');
    await tapKey(tester, 'language.ur');
    await tester.pumpAndSettle();

    expect(
      {for (final RequestOptions r in app.requests) '${r.method} ${r.path}'},
      {'GET /v1/config'},
    );
  });
}
