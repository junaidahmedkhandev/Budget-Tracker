@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';
import 'golden_matrix.dart';

/// The Phase 1 screens in the full matrix (PLAN §17.1: components and key
/// screens): Home, More, the forced-update screen and the startup error screen.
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

    // The startup error screen, one set per kind of failure (ADR-0002): the
    // key reasons (`data_error`), a temporary one, a full disk, a damaged
    // file (start fresh offered at once), an unexpected error (update the
    // app) and a failure outside the data.
    for (final (folder, failure) in [
      (
        'data_error',
        StartupFailure.of(
          const DatabaseUnavailable(DatabaseUnavailableReason.keyUnreadable),
          StartupStage.database,
        ),
      ),
      (
        'data_error_temporary',
        StartupFailure.of(
          const DatabaseUnavailable(DatabaseUnavailableReason.temporary),
          StartupStage.database,
        ),
      ),
      (
        'data_error_disk_full',
        StartupFailure.of(
          const DatabaseUnavailable(DatabaseUnavailableReason.diskFull),
          StartupStage.database,
        ),
      ),
      (
        'data_error_damaged',
        StartupFailure.of(
          const DatabaseUnavailable(DatabaseUnavailableReason.fileDamaged),
          StartupStage.database,
        ),
      ),
      (
        'data_error_unexpected',
        StartupFailure.of(
          const DatabaseUnavailable(DatabaseUnavailableReason.unexpected),
          StartupStage.database,
        ),
      ),
      (
        'app_start_error',
        StartupFailure.of(const FormatException(), StartupStage.appInfo),
      ),
    ]) {
      testWidgets('$folder ${variant.fileName}', skip: skipGoldens, (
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
            failure: failure,
            onRetry: () async => failure,
            onStartFresh: () async => failure,
          ),
        );
        await tester.pumpAndSettle();

        await expectGolden(
          tester,
          find.byType(DatabaseErrorApp),
          'screens/$folder/${variant.fileName}.png',
        );
      });
    }
  }
}
