import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';

/// The set-aside data in widget tests: a list in memory.
final class FakeSetAsideData implements SetAsideData {
  new([List<SetAsideFile> files = const []]) : files = [...files];

  final List<SetAsideFile> files;

  /// What the next restore returns.
  RestoreOutcome restoreOutcome = const RestoreStarted();

  /// Thrown by the next list or delete, when set.
  Exception? failure;

  final restored = <String>[];
  final deletedFiles = <String>[];

  @override
  Future<List<SetAsideFile>> list() async {
    if (failure case final error?) {
      throw error;
    }
    return [...files];
  }

  @override
  Future<RestoreOutcome> restore(String file) async {
    restored.add(file);
    return restoreOutcome;
  }

  @override
  Future<void> delete(String file) async {
    if (failure case final error?) {
      throw error;
    }
    deletedFiles.add(file);
    files.removeWhere((entry) => entry.file == file);
  }
}
