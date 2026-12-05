import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void>? _loaded;

/// Loads the app's real fonts (Inter, Noto Nastaliq Urdu, Noto Naskh Arabic
/// and the Lucide icons) into this test process, once.
///
/// The default test font draws every glyph as a full-em block, so anything
/// that depends on text width (shrink-to-fit, a layout that moves an amount
/// to its own line) must be tested with the real fonts. The golden tests load
/// them in `test/goldens/flutter_test_config.dart`; other tests call this in
/// `setUpAll`. Fonts stay loaded for the rest of the test file (each file
/// runs in its own process).
Future<void> loadRealFonts() => _loaded ??= _loadAll();

Future<void> _loadAll() async {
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
