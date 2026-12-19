@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/account_app.dart';
import '../helpers/test_app.dart';
import 'golden_matrix.dart';

/// The 2D push 5 screens in the full matrix (PLAN §17.1): Home with the
/// remote config's notices (info and warning dismissible, critical not), and
/// the maintenance banner above Home and the sign-in screen.
void main() {
  const phone = Size(360, 760);

  final notices = [
    noticeJson(
      'n-info',
      title: 'New version',
      body: 'Version 1.5 is on the Play Store.',
      urTitle: 'نیا ورژن',
      urBody: 'ورژن 1.5 پلے اسٹور پر ہے۔',
    ),
    noticeJson(
      'n-warning',
      severity: 'warning',
      title: 'Slow backup',
      body: 'Backup may be slow today.',
      urTitle: 'سست بیک اپ',
      urBody: 'آج بیک اپ سست ہو سکتا ہے۔',
    ),
    noticeJson(
      'n-critical',
      severity: 'critical',
      title: 'Update needed soon',
      body: 'This version stops working on 1 March.',
      urTitle: 'جلد اپ ڈیٹ ضروری',
      urBody: 'یہ ورژن یکم مارچ کو کام کرنا بند کر دے گا۔',
    ),
  ];
  const maintenance = {'active': true, 'message': null};

  Future<AccountApp> start(
    WidgetTester tester, {
    required bool urdu,
    List<Map<String, Object?>> notices = const [],
    Map<String, Object?> maintenance = const {'active': false, 'message': null},
  }) => pumpAccountApp(
    tester,
    size: phone,
    language: urdu ? 'ur' : 'en',
    settings: {
      SettingsKeys.remoteConfig: cachedConfigSetting(
        notices: notices,
        maintenance: maintenance,
      ),
    },
  );

  final screens =
      <(String, Future<void> Function(WidgetTester tester, bool urdu))>[
        (
          'home_notices',
          (tester, urdu) async {
            await start(tester, urdu: urdu, notices: notices);
          },
        ),
        (
          'home_maintenance',
          (tester, urdu) async {
            await start(tester, urdu: urdu, maintenance: maintenance);
          },
        ),
        (
          'sign_in_maintenance',
          (tester, urdu) async {
            final app = await start(
              tester,
              urdu: urdu,
              maintenance: maintenance,
            );
            await app.go(tester, Routes.signIn);
          },
        ),
      ];

  for (final variant in goldenVariants) {
    for (final (name, open) in screens) {
      testWidgets('$name ${variant.fileName}', skip: skipGoldens, (
        tester,
      ) async {
        applyGoldenWindow(tester, variant, size: phone);
        await open(tester, variant.rtl);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        await expectGolden(
          tester,
          find.byType(KitaabApp),
          'screens/$name/${variant.fileName}.png',
        );
      });
    }
  }
}
