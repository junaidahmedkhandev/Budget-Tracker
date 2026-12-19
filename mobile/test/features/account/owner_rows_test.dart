import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/consent_log.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';

import '../../helpers/account_app.dart';

/// The user-scope rows belong to the install's local owner ID, also after a
/// sign-in (2D plan §2): signing out or a deleted account removes the
/// account's cached profile, never the install's settings or consent.
void main() {
  for (final reason in [
    SignOutReason.userSignedOut,
    SignOutReason.accountDeleted,
  ]) {
    testWidgets('${reason.name}: the settings, consent and owner ID stay', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      final container = app.container;
      final ownerId = container.read(localOwnerIdProvider);
      container.read(appLocaleProvider.notifier).select(AppLocales.urdu);
      await tester.runAsync(() async {
        await container
            .read(userSettingsControllerProvider.notifier)
            .setNumberGrouping(DigitGrouping.southAsian);
        await container
            .read(consentLogProvider)
            .record(ownerId, ConsentFeature.analytics, granted: false);
      });
      await tester.pumpAndSettle();
      final db = container.read(appDatabaseProvider);
      Future<Map<String, String>> kv() async => (await tester.runAsync(
        () => container.read(localSettingsStoreProvider).readAll(),
      ))!;
      expect(await kv(), contains(SettingsKeys.accountProfile));

      await tester.runAsync(
        () => container.read(authSessionProvider).signOut(reason),
      );
      await tester.pumpAndSettle();

      expect(container.read(authSessionProvider).state, isA<SignedOut>());
      expect(await kv(), isNot(contains(SettingsKeys.accountProfile)));
      expect(container.read(localOwnerIdProvider), ownerId);
      final settings = (await tester.runAsync(
        () => db.select(db.userSettingsRows).get(),
      ))!.single;
      expect(settings.userId, ownerId);
      expect(settings.language, 'ur');
      expect(settings.numberGrouping, 'south_asian');
      final consent = (await tester.runAsync(
        () => db.select(db.consentRecords).get(),
      ))!.single;
      expect(consent.userId, ownerId);
      expect(
        await tester.runAsync(() => db.select(db.syncQueue).get()),
        hasLength(2),
      );
      expect(container.read(appLocaleProvider), AppLocales.urdu);
    });
  }
}
