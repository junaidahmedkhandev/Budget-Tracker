@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';
import 'golden_matrix.dart';

/// The Phase 1 screens in the full matrix (PLAN §17.1: components and key
/// screens): Home, More, the forced-update screen and the data error screen.
void main() {
  const phone = Size(360, 760);

  for (final variant in goldenVariants) {
    final language = {SettingsKeys.language: variant.rtl ? 'ur' : 'en'};

    testWidgets('home ${variant.fileName}', skip: skipGoldens, (tester) async {
      applyGoldenWindow(tester, variant, size: phone);
      await pumpApp(tester, settings: language);

      await expectGolden(
        tester,
        find.byType(KitaabApp),
        'screens/home/${variant.fileName}.png',
      );
    });

    testWidgets('more ${variant.fileName}', skip: skipGoldens, (tester) async {
      applyGoldenWindow(tester, variant, size: phone);
      await pumpApp(tester, settings: language);
      await tester.tap(find.byKey(const Key('nav.more')).hitTestable());
      await tester.pumpAndSettle();

      await expectGolden(
        tester,
        find.byType(KitaabApp),
        'screens/more/${variant.fileName}.png',
      );
    });

    testWidgets('forced update ${variant.fileName}', skip: skipGoldens, (
      tester,
    ) async {
      applyGoldenWindow(tester, variant, size: phone);
      await pumpApp(
        tester,
        settings: {
          ...language,
          SettingsKeys.remoteConfig: cachedConfigSetting(
            minSupportedVersion: '9.0.0',
          ),
        },
      );

      await expectGolden(
        tester,
        find.byType(KitaabApp),
        'screens/forced_update/${variant.fileName}.png',
      );
    });

    testWidgets('data error ${variant.fileName}', skip: skipGoldens, (
      tester,
    ) async {
      applyGoldenWindow(tester, variant, size: phone);
      final locale = Locale(variant.rtl ? 'ur' : 'en');
      tester.platformDispatcher
        ..localeTestValue = locale
        ..localesTestValue = [locale];
      addTearDown(() {
        tester.platformDispatcher
          ..clearLocaleTestValue()
          ..clearLocalesTestValue();
      });
      await tester.pumpWidget(
        DatabaseErrorApp(
          onRetry: () async => false,
          onStartFresh: () async => false,
        ),
      );
      await tester.pumpAndSettle();

      await expectGolden(
        tester,
        find.byType(DatabaseErrorApp),
        'screens/data_error/${variant.fileName}.png',
      );
    });
  }
}
