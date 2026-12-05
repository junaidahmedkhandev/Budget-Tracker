import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'runners.dart';
import 'vectors.dart';

/// The catalog test (PLAN §17.2, ADR-0022): files, catalog and Dart runners
/// must agree, and every suite follows schema.json.
void main() {
  const nonSuiteFiles = {'catalog.json', 'schema.json'};
  final suiteName = RegExp(r'^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$');
  final errorCode = RegExp(r'^[a-z][a-z0-9_]*$');

  test('every suite file is in the catalog and every entry has its file', () {
    final rootPath = Vectors.root.path;
    final onDisk =
        Vectors.root
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .map(
              (f) => f.path
                  .substring(rootPath.length + 1)
                  .replaceAll(Platform.pathSeparator, '/'),
            )
            .where((f) => !nonSuiteFiles.contains(f))
            .toList()
          ..sort();
    final inCatalog = Vectors.catalog().map((e) => e.file).toList()..sort();

    expect(inCatalog, onDisk);
  });

  test('every catalog entry names its file and suite consistently', () {
    for (final entry in Vectors.catalog()) {
      expect(entry.file, '${entry.suite.replaceAll('.', '/')}.json');
      expect(Vectors.readJson(entry.file)['suite'], entry.suite);
    }
  });

  test('every suite follows the schema and has unique case names', () {
    for (final entry in Vectors.catalog()) {
      final root = Vectors.readJson(entry.file);
      final where = entry.file;
      expect(root.keys.toList()..sort(), [
        'cases',
        'description',
        'suite',
        'version',
      ], reason: where);
      expect(
        suiteName.hasMatch(root['suite']! as String),
        isTrue,
        reason: where,
      );
      expect(
        root['version'],
        isA<int>().having((v) => v, 'version', greaterThanOrEqualTo(1)),
      );
      expect(
        (root['description']! as String).trim(),
        isNotEmpty,
        reason: where,
      );

      final cases = (root['cases']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(cases, isNotEmpty, reason: where);
      final names = <String>[];
      for (final c in cases) {
        final name = c['name']! as String;
        final caseWhere = '$where / $name';
        names.add(name);
        expect(c.keys.toList()..sort(), [
          'expected',
          'input',
          'name',
        ], reason: caseWhere);
        expect(name, isNotEmpty, reason: caseWhere);
        expect(c['input'], isA<Map<String, Object?>>(), reason: caseWhere);
        final expected = c['expected']! as Map<String, Object?>;
        expect(expected, isNotEmpty, reason: caseWhere);
        if (expected.containsKey('error')) {
          expect(expected.keys, ['error'], reason: caseWhere);
          expect(
            errorCode.hasMatch(expected['error']! as String),
            isTrue,
            reason: caseWhere,
          );
        }
      }
      expect(
        names.toSet().length,
        names.length,
        reason: '$where has duplicate case names',
      );
    }
  });

  test(
    'every suite marked for dart has a runner, and no runner is unmarked',
    () {
      final marked =
          Vectors.catalog()
              .where((e) => e.stacks.contains('dart'))
              .map((e) => e.suite)
              .toList()
            ..sort();
      final runners = dartRunners.keys.toList()..sort();

      expect(runners, marked);
    },
  );

  test('the bundled currency table is byte-identical to the contract', () {
    final contract = File(
      '${Vectors.contracts.path}/reference/currencies.json',
    );
    final bundled = File(
      '${Vectors.contracts.parent.path}/mobile/assets/seed/currencies.json',
    );

    expect(bundled.readAsBytesSync(), contract.readAsBytesSync());
  });
}
