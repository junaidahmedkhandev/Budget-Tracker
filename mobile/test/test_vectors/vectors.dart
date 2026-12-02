import 'dart:convert';
import 'dart:io';

/// One case of a suite in contracts/test-vectors.
typedef VectorCase = ({
  String name,
  Map<String, Object?> input,
  Map<String, Object?> expected,
});

/// Runs one case's input and returns the result fields, or throws a
/// `DomainRuleException` whose code is compared with the expected error.
typedef VectorRunner = Map<String, Object?> Function(
  Map<String, Object?> input,
);

/// Reads the shared test vectors from the repository (PLAN §17.2). Tests run
/// with `mobile/` as the working directory; the folder is found by walking up,
/// so a test started from elsewhere in the repo works too.
abstract final class Vectors {
  static final Directory root = _findRoot();

  static File file(String relativePath) =>
      File('${root.path}${Platform.pathSeparator}$relativePath');

  static Map<String, Object?> readJson(String relativePath) =>
      jsonDecode(file(relativePath).readAsStringSync()) as Map<String, Object?>;

  /// The catalog entries: suite, file and stacks.
  static List<({String suite, String file, List<String> stacks})> catalog() {
    final suites = readJson('catalog.json')['suites']! as List<Object?>;
    return [
      for (final entry in suites.cast<Map<String, Object?>>())
        (
          suite: entry['suite']! as String,
          file: entry['file']! as String,
          stacks: (entry['stacks']! as List<Object?>).cast<String>(),
        ),
    ];
  }

  static List<VectorCase> cases(String relativePath) {
    final cases = readJson(relativePath)['cases']! as List<Object?>;
    return [
      for (final c in cases.cast<Map<String, Object?>>())
        (
          name: c['name']! as String,
          input: c['input']! as Map<String, Object?>,
          expected: c['expected']! as Map<String, Object?>,
        ),
    ];
  }

  /// The repository's contracts/ folder.
  static Directory get contracts => root.parent;

  static Directory _findRoot() {
    var dir = Directory.current.absolute;
    while (true) {
      final candidate = Directory(
        '${dir.path}${Platform.pathSeparator}contracts'
        '${Platform.pathSeparator}test-vectors',
      );
      if (candidate.existsSync()) {
        return candidate;
      }
      final parent = dir.parent;
      if (parent.path == dir.path) {
        throw StateError(
          'contracts/test-vectors not found above ${Directory.current}',
        );
      }
      dir = parent;
    }
  }
}
