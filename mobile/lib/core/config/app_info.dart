import 'package:kitaab/core/config/app_version.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_info.g.dart';

/// The installed app's identity, read once before the first frame.
@immutable
final class AppInfo {
  const new({required this.version, required this.packageName});

  final AppVersion version;

  /// The application ID, for example `com.example.kitaab.dev`.
  final String packageName;

  /// The app's Google Play page.
  Uri get storePage =>
      Uri.https('play.google.com', '/store/apps/details', {'id': packageName});
}

/// Set in `main` from package_info_plus; tests override it.
@Riverpod(keepAlive: true)
AppInfo appInfo(Ref ref) => throw StateError(
  'appInfoProvider is read in main() before runApp and must be overridden.',
);
