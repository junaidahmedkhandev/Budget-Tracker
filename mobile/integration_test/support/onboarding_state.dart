import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:path_provider/path_provider.dart';

/// Sets whether onboarding is finished in the app's own database on the
/// device, before `app.main()` opens it (the same files and key the app
/// uses). [done] false also forgets the analytics choice, so the flow starts
/// from step 1 with nothing chosen.
Future<void> setOnboardingDone({required bool done}) async {
  final opened = await openEncryptedDatabase(
    filesDirectory: await getApplicationSupportDirectory(),
    keys: SecureKeyStore(),
  );
  final database = AppDatabase(opened.executor);
  try {
    final settings = LocalSettingsStore(database);
    if (done) {
      await settings.write(
        SettingsKeys.onboardingCompletedAt,
        DateTime.now().toUtc().toIso8601String(),
      );
    } else {
      for (final key in [
        SettingsKeys.onboardingCompletedAt,
        SettingsKeys.analytics,
        SettingsKeys.installId,
      ]) {
        await settings.remove(key);
      }
    }
  } finally {
    await database.close();
  }
}
