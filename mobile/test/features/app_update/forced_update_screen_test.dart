import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_update/presentation/forced_update_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

/// The forced-update screen (PLAN §19 Phase 1: widget test plus a manual
/// check on the phone).
void main() {
  final unsupported = {
    SettingsKeys.remoteConfig: cachedConfigSetting(
      minSupportedVersion: '9.0.0',
    ),
  };

  testWidgets('blocks the app from the first frame when the cache says so', (
    tester,
  ) async {
    await pumpApp(tester, settings: unsupported);

    expect(find.text('Update required'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('blocks the app from the first frame after an earlier 426 '
      '(stop C, F1)', (tester) async {
    await pumpApp(
      tester,
      settings: {SettingsKeys.unsupportedVersion: '$testAppVersion'},
    );

    expect(find.byType(ForcedUpdateScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('no route gets past it', (tester) async {
    final container = await pumpApp(tester, settings: unsupported);

    container.read(appRouterProvider).go(Routes.more);
    await tester.pumpAndSettle();

    expect(find.byType(ForcedUpdateScreen), findsOneWidget);
  });

  testWidgets('Update opens the Play page for this app ID', (tester) async {
    final opened = <Uri>[];
    await pumpApp(
      tester,
      settings: unsupported,
      overrides: [
        storeLauncherProvider.overrideWithValue((page) async {
          opened.add(page);
          return true;
        }),
      ],
    );

    await tester.tap(find.byKey(const Key('forcedUpdate.update')));
    await tester.pumpAndSettle();

    expect(opened, [
      Uri.parse(
        'https://play.google.com/store/apps/details?id=com.example.kitaab.dev',
      ),
    ]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('says so when the store cannot be opened', (tester) async {
    await pumpApp(
      tester,
      settings: unsupported,
      overrides: [storeLauncherProvider.overrideWithValue((_) async => false)],
    );

    await tester.tap(find.byKey(const Key('forcedUpdate.update')));
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't open the store. Update the app from Google Play."),
      findsOneWidget,
    );
  });

  testWidgets('a 426 during use switches to it, and a lowered minimum '
      'returns to the app', (tester) async {
    final container = await pumpApp(tester);
    expect(find.byType(NavigationBar), findsOneWidget);

    container.read(forcedUpdateProvider.notifier).markUnsupported();
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdateScreen), findsOneWidget);

    container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
      (_) => FakeHttpAdapter.json(remoteConfigJson()),
    );
    await tester.runAsync(
      () => container.read(forcedUpdateProvider.notifier).refresh(),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(
      container.read(appRouterProvider).state.matchedLocation,
      Routes.home,
    );
  });

  testWidgets('is translated and right to left in Urdu', (tester) async {
    await pumpApp(
      tester,
      settings: {...unsupported, SettingsKeys.language: 'ur'},
    );

    expect(find.text('اپ ڈیٹ ضروری ہے'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(ForcedUpdateScreen))),
      TextDirection.rtl,
    );
  });
}
