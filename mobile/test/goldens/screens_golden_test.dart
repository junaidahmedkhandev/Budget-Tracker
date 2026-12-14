@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_set_aside_data.dart';
import '../helpers/test_app.dart';
import 'golden_matrix.dart';

/// The Phase 1 screens in the full matrix (PLAN §17.1: components and key
/// screens): Home, More, the forced-update screen and the startup error screen,
/// with its set-aside data manager (2C push 6).
void main() {
  const phone = Size(360, 760);
  final setAsideFiles = [
    SetAsideFile(
      file: 'kitaab.db.set-aside-20261201T093000-0a1b2c3d',
      reason: SetAsideReason.startFresh,
      at: DateTime.utc(2026, 12, 1, 9, 30),
      bytes: 2 * 1024 * 1024 + 400 * 1024,
      hasKey: true,
    ),
    const SetAsideFile(
      file: 'kitaab.db.unreadable-20251101',
      reason: SetAsideReason.legacy,
      at: null,
      bytes: 640 * 1024,
      hasKey: false,
    ),
  ];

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
      // A damaged file with data set aside before: its manager's button too.
      for (final withSetAside in [
        false,
        if (folder == 'data_error_damaged') true,
      ]) {
        final name = '$folder${withSetAside ? '_set_aside' : ''}';
        testWidgets('$name ${variant.fileName}', skip: skipGoldens, (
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
              onSignInToRestore: () async => failure,
              setAside: FakeSetAsideData(
                withSetAside ? setAsideFiles : const [],
              ),
            ),
          );
          await tester.pumpAndSettle();

          await expectGolden(
            tester,
            find.byType(DatabaseErrorApp),
            'screens/$name/${variant.fileName}.png',
          );
        });
      }
    }

    testWidgets('set_aside_data ${variant.fileName}', skip: skipGoldens, (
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
      final failure = StartupFailure.of(
        const DatabaseUnavailable(DatabaseUnavailableReason.fileDamaged),
        StartupStage.database,
      );
      await tester.pumpWidget(
        DatabaseErrorApp(
          failure: failure,
          onRetry: () async => failure,
          onStartFresh: () async => failure,
          onSignInToRestore: () async => failure,
          setAside: FakeSetAsideData(setAsideFiles),
        ),
      );
      await tester.pumpAndSettle();
      // At 2x text the button is below the fold.
      await tester.ensureVisible(
        find.byKey(const Key('databaseError.setAside')),
      );
      await tester.tap(find.byKey(const Key('databaseError.setAside')));
      await tester.pumpAndSettle();

      await expectGolden(
        tester,
        find.byType(DatabaseErrorApp),
        'screens/set_aside_data/${variant.fileName}.png',
      );
    });
  }
}
