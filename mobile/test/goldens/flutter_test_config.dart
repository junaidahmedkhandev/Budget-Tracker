import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the real fonts before the golden tests in this folder, so images
/// show Inter, Nastaliq and the Lucide icons instead of the test font's
/// boxes (PLAN §17.1). Only tests under test/goldens/ pay for this.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _loadFont('Inter', 'assets/fonts/Inter-Variable.ttf');
  await _loadFont(
    'NotoNastaliqUrdu',
    'assets/fonts/NotoNastaliqUrdu-Variable.ttf',
  );
  await _loadFont(
    'NotoNaskhArabic',
    'assets/fonts/NotoNaskhArabic-Variable.ttf',
  );
  await _loadFont(
    'packages/flutter_lucide/lucide',
    _packageFile('flutter_lucide', 'fonts/lucide.ttf'),
  );
  await testMain();
}

Future<void> _loadFont(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.syncValue(ByteData.sublistView(bytes)));
  await loader.load();
}

/// A file in a package's lib/ folder, found through
/// .dart_tool/package_config.json (flutter_tester can't resolve package URIs).
String _packageFile(String package, String path) {
  final configFile = File('.dart_tool/package_config.json');
  final config =
      jsonDecode(configFile.readAsStringSync()) as Map<String, Object?>;
  final entry = (config['packages']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .firstWhere((p) => p['name'] == package);
  // rootUri has no trailing slash; without one, resolving 'lib/' against it
  // would replace the package's folder name.
  final rootUri = entry['rootUri']! as String;
  final root = configFile.absolute.uri.resolve(
    rootUri.endsWith('/') ? rootUri : '$rootUri/',
  );
  final lib = root.resolve('${entry['packageUri']}');
  return lib.resolve(path).toFilePath();
}
