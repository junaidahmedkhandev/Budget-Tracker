import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'set_aside_data.g.dart';

/// The data set aside on this phone, and what the user can do with it (2C
/// plan §2.3): restore one as the current data, or delete one for good. The
/// database error screen and Settings show it.
abstract interface class SetAsideData {
  /// The set-aside files still on this phone, oldest first.
  Future<List<SetAsideFile>> list();

  /// Makes [file] the current data and restarts the app on it, after its
  /// key was checked; the data in use is set aside, never deleted.
  Future<RestoreOutcome> restore(String file);

  /// Deletes [file] and its key entry for good.
  Future<void> delete(String file);
}

/// What came of a restore.
sealed class RestoreOutcome {
  const new();
}

/// The app runs on the restored data now; the screen that asked is gone.
final class RestoreStarted extends RestoreOutcome {
  const new();
}

/// Refused before anything changed.
final class RestoreRefused extends RestoreOutcome {
  const new(this.problem);

  final SetAsideRestoreProblem problem;
}

/// The restore ran, but the app couldn't start on the result: the error
/// screen shows why.
final class RestoreFailed extends RestoreOutcome {
  const new(this.failure);

  final StartupFailure failure;
}

/// The phone's set-aside data. `main` provides it (`app_startup.dart`);
/// tests override it.
@Riverpod(keepAlive: true)
SetAsideData setAsideData(Ref ref) => throw StateError(
  'setAsideDataProvider is provided by the startup and must be overridden.',
);

/// The set-aside files, for Settings: its row shows only when there are any.
@riverpod
Future<List<SetAsideFile>> setAsideFiles(Ref ref) =>
    ref.watch(setAsideDataProvider).list();
