import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/crash/crash_scrubbing.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';

/// An email link's token is a secret (2C plan §2.1, owner's addition a): a
/// reset link opened as a deep link (the whole URL, as Flutter 3.50.1's Android
/// embedding sends it, and the path-only form older ones sent; while running
/// and at a cold start) and as a pasted link, each once with a success and once
/// refused, never puts the token or the full link in a log
/// line, a crash report or its breadcrumbs (navigation and HTTP), the route
/// stack, `GoRouterState.uri`, the route reported to the platform, or the
/// restoration data. (The app has no `print` calls: the `avoid_print` lint
/// forbids them; logs go through `debugPrint`.)
void main() {
  const token = 'LinkTokenNeedle_0123456789-abc';
  const newPassword = 'a new password 9';
  const link = 'http://localhost:8080/reset-password#u=$testUserId&t=$token';
  const pathOnly = '/reset-password#u=$testUserId&t=$token';

  for (final (how, incoming, mode) in [
    ('a deep link (whole URL)', link, _Open.running),
    ('a deep link (path only)', pathOnly, _Open.running),
    ('a cold-start link (whole URL)', link, _Open.coldStart),
    ('a cold-start link (path only)', pathOnly, _Open.coldStart),
    ('a pasted link', link, _Open.pasted),
  ]) {
    final pasted = mode == _Open.pasted;
    for (final refused in [false, true]) {
      final outcome = refused ? 'refused' : 'accepted';

      testWidgets('$how, $outcome, leaves no trace', (tester) async {
        final logs = <String>[];
        final previousDebugPrint = debugPrint;
        debugPrint = (message, {wrapWidth}) => logs.add('$message');
        addTearDown(() => debugPrint = previousDebugPrint);

        final reported = <MethodCall>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.navigation,
          (call) async {
            reported.add(call);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.navigation,
            null,
          ),
        );

        if (mode == _Open.coldStart) {
          tester.platformDispatcher.defaultRouteNameTestValue = incoming;
          addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
        }
        final app = await pumpAccountApp(
          tester,
          respond: (request) =>
              refused && request.path == '/v1/auth/password/reset'
              ? fieldProblem('token', 'token_invalid')
              : null,
        );
        final router = app.container.read(appRouterProvider);
        final locations = <String>[];
        final crumbs = <Breadcrumb>[];
        var previous = router.routerDelegate.currentConfiguration.uri;
        void recordRoute() {
          final configuration = router.routerDelegate.currentConfiguration;
          locations
            ..add(configuration.uri.toString())
            ..add(router.state.uri.toString())
            ..addAll(configuration.matches.map((m) => m.matchedLocation));
          // What Sentry's navigation observer would record.
          crumbs.add(
            Breadcrumb(
              type: 'navigation',
              category: 'navigation',
              data: {
                'from': previous.toString(),
                'to': configuration.uri.toString(),
              },
            ),
          );
          previous = configuration.uri;
        }

        router.routerDelegate.addListener(recordRoute);
        addTearDown(() => router.routerDelegate.removeListener(recordRoute));
        recordRoute();

        if (mode == _Open.pasted) {
          router.go('/paste-link');
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('pasteLink.field')),
            link,
          );
          await tester.tap(find.byKey(const Key('pasteLink.open')));
          await tester.pumpAndSettle();
        } else if (mode == _Open.running) {
          await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            'flutter/navigation',
            const JSONMethodCodec().encodeMethodCall(
              MethodCall('pushRouteInformation', {
                'location': incoming,
                'state': null,
              }),
            ),
            (_) {},
          );
          await tester.pumpAndSettle();
        }
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/reset-password',
        );
        await tester.enterText(
          find.byKey(const Key('emailLink.password')),
          newPassword,
        );
        await tester.tap(find.byKey(const Key('emailLink.submit')));
        await tester.pumpAndSettle();

        // Controls: the link reached the server, and the outcome showed.
        final reset = app.to('/v1/auth/password/reset').single;
        expect((reset.data as Map)['token'], token);
        expect(
          find.byKey(Key(refused ? 'emailLink.failure' : 'emailLink.done')),
          findsOneWidget,
        );
        expect(app.clipboard.clears, pasted && !refused ? 1 : 0);
        expect(locations, isNotEmpty);
        expect(reported, isNotEmpty);

        for (final request in app.requests) {
          crumbs.add(
            Breadcrumb.http(
              url: request.uri,
              method: request.method,
              statusCode: refused ? 400 : 204,
            ),
          );
        }
        final error = tester.takeException();
        final event = scrubEvent(
          SentryEvent(
            throwable: error,
            breadcrumbs: [
              for (final crumb in crumbs) ?scrubBreadcrumb(crumb, Hint()),
            ],
          ),
          Hint(),
        );

        // No restoration data exists to hold the link: the app has no
        // restoration scope (MaterialApp.router has no restorationScopeId).
        expect(
          tester.binding.restorationManager.debugRootBucketAccessed,
          isFalse,
        );

        // The link left the holder when its screen took it.
        expect(
          app.container
              .read(pendingEmailLinkProvider)
              .take(EmailLinkPage.resetPassword),
          isNull,
        );

        final haystacks = {
          'logs': logs.join('\n'),
          'route stack': locations.join('\n'),
          'navigation breadcrumbs': jsonEncode([
            for (final crumb in crumbs) crumb.toJson(),
          ]),
          'crash report': jsonEncode(event.toJson()),
          'route reported to the platform': [
            for (final call in reported) '${call.method} ${call.arguments}',
          ].join('\n'),
        };
        for (final MapEntry(key: where, value: text) in haystacks.entries) {
          expect(text, isNot(contains(token)), reason: where);
          expect(text, isNot(contains('#u=')), reason: where);
          expect(text, isNot(contains(link)), reason: where);
          expect(text, isNot(contains(pathOnly)), reason: where);
        }
      });
    }
  }
}

/// How the link arrives.
enum _Open { running, coldStart, pasted }
