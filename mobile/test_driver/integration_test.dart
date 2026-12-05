import 'package:integration_test/integration_test_driver.dart';

/// `flutter drive` entry point for integration tests that must run in profile
/// mode, like the memory scenario (PLAN §3.4). It writes the test's
/// `reportData` to build/integration_response_data.json, also when the test
/// fails: a memory run over budget is when its numbers are needed most.
Future<void> main() => integrationDriver(writeResponseOnFailure: true);
