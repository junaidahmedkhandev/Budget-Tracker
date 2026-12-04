import 'dart:async';

import '../helpers/real_fonts.dart';

/// Loads the real fonts before the golden tests in this folder, so images
/// show Inter, Nastaliq and the Lucide icons instead of the test font's
/// boxes (PLAN §17.1). Only tests under test/goldens/ pay for this; other
/// tests that measure text call [loadRealFonts] themselves.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await loadRealFonts();
  await testMain();
}
