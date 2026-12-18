import 'package:clock/clock.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings.dart';
import 'package:kitaab/core/settings/user_settings_repository.dart';
import 'package:kitaab/core/time/local_date.dart';
import 'package:uuid/uuid.dart';

/// What the app reads before its first frame (PLAN §3.4).
typedef LocalDataSnapshot = ({
  Map<String, String> settings,
  UserSettings? userSettings,
});

/// Prepares the local data at every start, before the first frame, in one
/// transaction:
/// - makes the local owner ID and the install date on the first start
///   (2D plan §2);
/// - moves a language saved by schema 1 into `user_settings`.
///
/// The move happens here rather than in the 1 → 2 migration, so a new
/// database and an upgraded one take the same path, and the new row gets its
/// IDs and timestamps from the same code as every other change.
final class LocalData {
  new(this._db);

  final AppDatabase _db;

  Future<LocalDataSnapshot> prepare() => _db.transaction(() async {
    final store = LocalSettingsStore(_db);
    final saved = await store.readAll();

    var ownerId = saved[SettingsKeys.localOwnerId];
    if (ownerId == null) {
      ownerId = const Uuid().v4();
      await store.write(SettingsKeys.localOwnerId, ownerId);
    }
    if (!saved.containsKey(SettingsKeys.installDate)) {
      final today = clock.now();
      await store.write(
        SettingsKeys.installDate,
        LocalDate(today.year, today.month, today.day).toString(),
      );
    }

    final repository = UserSettingsRepository(_db);
    final legacyLanguage = saved[SettingsKeys.legacyLanguage];
    if (legacyLanguage != null) {
      if (AppLocales.supported.any((l) => l.languageCode == legacyLanguage)) {
        await repository.update(
          ownerId,
          (settings) => settings.copyWith(language: legacyLanguage),
        );
      }
      await store.remove(SettingsKeys.legacyLanguage);
    }

    return (
      settings: await store.readAll(),
      userSettings: await repository.read(ownerId),
    );
  });
}
