import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/config/maintenance.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/settings/presentation/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/test_app.dart';

/// The overlays on screen (owner, 2D answer 5): notices on Home, and the
/// maintenance banner above the tabs and the sign-in screens.
void main() {
  final notices = [
    noticeJson(
      'n-info',
      title: 'New version',
      body: 'Version 1.5 is on the Play Store.',
      urTitle: 'نیا ورژن',
      urBody: 'ورژن 1.5 پلے اسٹور پر ہے۔',
    ),
    noticeJson('n-critical', severity: 'critical', title: 'Act now'),
  ];

  Future<AccountApp> start(
    WidgetTester tester, {
    List<Map<String, Object?>> notices = const [],
    Map<String, Object?> maintenance = const {'active': false, 'message': null},
    String? language,
  }) => pumpAccountApp(
    tester,
    language: language,
    settings: {
      SettingsKeys.remoteConfig: cachedConfigSetting(
        notices: notices,
        maintenance: maintenance,
      ),
    },
  );

  Finder inNotice(String id, Finder finder) =>
      find.descendant(of: find.byKey(Key('notice.$id')), matching: finder);

  final maintenanceBanner = find.byKey(const Key('maintenance.banner'));

  group('notices on Home', () {
    testWidgets('each shows with its title and text', (tester) async {
      await start(tester, notices: notices);

      expect(find.text('\u2068New version\u2069'), findsOneWidget);
      expect(
        find.text('\u2068Version 1.5 is on the Play Store.\u2069'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('notice.n-critical')), findsOneWidget);
    });

    testWidgets('in Urdu, the Urdu text', (tester) async {
      await start(tester, notices: notices, language: 'ur');

      expect(find.text('\u2068نیا ورژن\u2069'), findsOneWidget);
      expect(
        find.text('\u2068ورژن 1.5 پلے اسٹور پر ہے۔\u2069'),
        findsOneWidget,
      );
    });

    testWidgets('an info notice is dismissed; a critical one has no '
        'dismiss button', (tester) async {
      await start(tester, notices: notices);
      final dismiss = find.byKey(const Key('noticeBanner.dismiss'));

      expect(inNotice('n-critical', dismiss), findsNothing);
      expect(
        tester.widget<IconButton>(inNotice('n-info', dismiss)).tooltip,
        'Dismiss',
      );
      await tester.tap(inNotice('n-info', dismiss));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notice.n-info')), findsNothing);
      expect(find.byKey(const Key('notice.n-critical')), findsOneWidget);
    });

    testWidgets('none without notices', (tester) async {
      await start(tester);

      expect(find.byType(NoticeBanner), findsNothing);
    });
  });

  group('maintenance', () {
    testWidgets('not on onboarding', (tester) async {
      await pumpAccountApp(
        tester,
        onboarded: false,
        settings: {
          SettingsKeys.remoteConfig: cachedConfigSetting(
            maintenance: {'active': true, 'message': null},
          ),
        },
      );

      expect(find.byKey(const Key('onboarding.language')), findsOneWidget);
      expect(maintenanceBanner, findsNothing);
    });

    testWidgets('no banner when the config says none', (tester) async {
      await start(tester);

      expect(maintenanceBanner, findsNothing);
    });

    testWidgets("above every tab, with the app's own text", (tester) async {
      final app = await start(
        tester,
        maintenance: {'active': true, 'message': null},
      );

      for (final route in [Routes.home, Routes.transactions, Routes.more]) {
        await app.go(tester, route);
        expect(maintenanceBanner, findsOneWidget);
      }
      expect(
        find.textContaining('Our server is under maintenance.'),
        findsOneWidget,
      );
    });

    testWidgets("the server's message, in the app's language", (tester) async {
      await start(
        tester,
        language: 'ur',
        maintenance: {
          'active': true,
          'message': {'en': 'Back at 3 pm.', 'ur': 'تین بجے واپس۔'},
        },
      );

      expect(find.text('\u2068تین بجے واپس۔\u2069'), findsOneWidget);
    });

    testWidgets('on the sign-in screens', (tester) async {
      final app = await start(
        tester,
        maintenance: {'active': true, 'message': null},
      );

      for (final route in [
        Routes.signIn,
        Routes.createAccount,
        Routes.forgotPassword,
      ]) {
        await app.go(tester, route);
        expect(maintenanceBanner, findsOneWidget, reason: route);
        // Drawn on a Material, so its text has the theme's style.
        expect(
          find.ancestor(of: maintenanceBanner, matching: find.byType(Material)),
          findsWidgets,
          reason: route,
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('it comes and goes without losing the open screen', (
      tester,
    ) async {
      final app = await start(tester);
      await app.go(tester, Routes.settings);
      expect(find.byType(SettingsScreen), findsOneWidget);

      app.container
          .read(maintenanceProvider.notifier)
          .reportServiceMaintenance();
      await tester.pumpAndSettle();

      expect(maintenanceBanner, findsOneWidget);
      expect(find.byType(SettingsScreen), findsOneWidget);
      // The banner pads for the status bar; the screen below doesn't again.
      final bannerTop = tester.getTopLeft(maintenanceBanner).dy;
      final appBarTop = tester.getTopLeft(find.byType(AppBar).last).dy;
      expect(appBarTop, greaterThan(bannerTop));
    });
  });
}
