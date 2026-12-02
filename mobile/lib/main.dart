import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Before the first frame, only: open the database, read the local settings
  // and the app's own version (PLAN §3.4). Everything else waits.
  final database = AppDatabase(openAppDatabase());
  final settings = await LocalSettingsStore(database).readAll();
  final package = await PackageInfo.fromPlatform();

  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(database),
      initialSettingsProvider.overrideWithValue(settings),
      appInfoProvider.overrideWithValue(
        AppInfo(
          version: AppVersion.parse(package.version),
          packageName: package.packageName,
        ),
      ),
    ],
  );
  runApp(
    UncontrolledProviderScope(container: container, child: const KitaabApp()),
  );

  // After the first frame (PLAN §3.4): remote config. Being offline keeps the
  // cached forced-update decision; the next start tries again.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      container
          .read(forcedUpdateProvider.notifier)
          .refresh()
          .catchError((Object _) {}, test: (error) => error is DioException),
    );
  });
}
