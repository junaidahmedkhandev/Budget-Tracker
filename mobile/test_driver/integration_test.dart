import 'package:integration_test/integration_test_driver.dart';

/// `flutter drive` entry point for integration tests that must run in profile
/// mode, like the memory scenario (PLAN §3.4). It writes the test's
/// `reportData` to build/integration_response_data.json.
Future<void> main() => integrationDriver();
