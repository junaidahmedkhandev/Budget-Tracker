import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';

import 'runners.dart';
import 'vectors.dart';

/// Runs every shared test-vector suite marked "dart" in catalog.json
/// (PLAN §17.2).
void main() {
  for (final entry in Vectors.catalog().where(
    (e) => e.stacks.contains('dart'),
  )) {
    final runner = dartRunners[entry.suite];
    if (runner == null) {
      // The catalog test reports the missing runner.
      continue;
    }
    group(entry.suite, () {
      for (final vector in Vectors.cases(entry.file)) {
        final error = vector.expected['error'];
        test(vector.name, skip: dartSkippedErrors[entry.suite]?[error], () {
          if (error != null) {
            expect(
              () => runner(vector.input),
              throwsA(
                isA<DomainRuleException>().having((e) => e.code, 'code', error),
              ),
            );
          } else {
            expect(runner(vector.input), equals(vector.expected));
          }
        });
      }
    });
  }
}
