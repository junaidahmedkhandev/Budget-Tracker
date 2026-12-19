@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/account_app.dart';
import 'golden_matrix.dart';

/// The 2D push 3 screens in the full matrix (PLAN §17.1): each onboarding
/// step (PLAN §11.2 wireframe 1), the currency list, the account step signed
/// in, Home with the guest's "Not backed up" chip and its sheet, and
/// Settings' Number format choice. Settings' own golden shows its new rows.
/// (Home's and More's own goldens are taken before the session has loaded,
/// so they show no chip.)
void main() {
  const phone = Size(360, 760);

  Future<AccountApp> start(
    WidgetTester tester, {
    required bool urdu,
    bool onboarded = false,
    bool signedIn = false,
  }) => pumpAccountApp(
    tester,
    onboarded: onboarded,
    signedIn: signedIn,
    size: phone,
    language: urdu ? 'ur' : 'en',
  );

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  /// [steps] times Continue, from the language step.
  Future<void> forward(WidgetTester tester, int steps) async {
    for (var i = 0; i < steps; i++) {
      await tapKey(tester, 'onboarding.continue');
    }
  }

  final screens =
      <(String, Future<void> Function(WidgetTester tester, bool urdu))>[
        (
          'onboarding_language',
          (tester, urdu) async {
            await start(tester, urdu: urdu);
          },
        ),
        (
          'onboarding_currency',
          (tester, urdu) async {
            await start(tester, urdu: urdu);
            await forward(tester, 1);
          },
        ),
        (
          'onboarding_currency_picker',
          (tester, urdu) async {
            await start(tester, urdu: urdu);
            await forward(tester, 1);
            await tapKey(tester, 'onboarding.currency.change');
          },
        ),
        (
          'onboarding_number_format',
          (tester, urdu) async {
            await start(tester, urdu: urdu);
            await forward(tester, 2);
          },
        ),
        (
          'onboarding_account',
          (tester, urdu) async {
            await start(tester, urdu: urdu);
            await forward(tester, 3);
          },
        ),
        (
          'onboarding_account_signed_in',
          (tester, urdu) async {
            await start(tester, urdu: urdu, signedIn: true);
            await forward(tester, 3);
          },
        ),
        (
          'onboarding_consent',
          (tester, urdu) async {
            await start(tester, urdu: urdu);
            await forward(tester, 4);
          },
        ),
        (
          'home_guest',
          (tester, urdu) async {
            await start(tester, urdu: urdu, onboarded: true);
          },
        ),
        (
          'guest_backup_sheet',
          (tester, urdu) async {
            await start(tester, urdu: urdu, onboarded: true);
            await tapKey(tester, 'guest.indicator');
          },
        ),
        (
          'settings_number_format',
          (tester, urdu) async {
            final app = await start(tester, urdu: urdu, onboarded: true);
            await app.go(tester, Routes.settings);
            await tapKey(tester, 'settings.numberFormat');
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
        // No text cursor in the image.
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
