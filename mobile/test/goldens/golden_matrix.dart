import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Goldens are made and compared on Linux only: font rendering differs
/// between systems (PLAN §17.1). The images come from the "Update goldens"
/// workflow, or `tool/update_goldens.ps1` in local Docker.
///
/// `GOLDENS_DRY_RUN=1` runs the golden tests anywhere, checking only that
/// every screen builds without an exception; it compares and writes no images.
final bool goldenDryRun = Platform.environment['GOLDENS_DRY_RUN'] == '1';

final bool skipGoldens = !Platform.isLinux && !goldenDryRun;

/// Compares [finder] with the golden image at [path], or in a dry run only
/// checks that nothing threw.
Future<void> expectGolden(
  WidgetTester tester,
  Finder finder,
  String path,
) async {
  if (goldenDryRun) {
    expect(finder, findsOneWidget);
    expect(tester.takeException(), isNull);
    return;
  }
  await expectLater(finder, matchesGoldenFile(path));
}

/// One cell of the golden matrix: light/dark × LTR/RTL × text 1.0/2.0.
typedef GoldenVariant = ({bool dark, bool rtl, bool largeText});

final List<GoldenVariant> goldenVariants = [
  for (final dark in [false, true])
    for (final rtl in [false, true])
      for (final largeText in [false, true])
        (dark: dark, rtl: rtl, largeText: largeText),
];

extension GoldenVariantName on GoldenVariant {
  /// For example `dark_rtl_2x`.
  String get fileName =>
      '${dark ? 'dark' : 'light'}_${rtl ? 'rtl' : 'ltr'}_'
      '${largeText ? '2x' : '1x'}';
}

/// A lowercase file-name form of [name].
String goldenSlug(String name) =>
    name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '_');

/// Sets the test window to [size] logical pixels at 1×, with the variant's
/// brightness and text scale; the language is set by each test.
void applyGoldenWindow(
  WidgetTester tester,
  GoldenVariant variant, {
  required Size size,
}) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher
    ..platformBrightnessTestValue = variant.dark
        ? Brightness.dark
        : Brightness.light
    ..textScaleFactorTestValue = variant.largeText ? 2 : 1;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher
      ..clearPlatformBrightnessTestValue()
      ..clearTextScaleFactorTestValue();
  });
}
