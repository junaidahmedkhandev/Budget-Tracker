@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/dev/gallery/gallery_samples.dart';
import 'package:material_ui/material_ui.dart';

import 'golden_matrix.dart';

/// Every design-system component in the gallery, in the full matrix:
/// light/dark × LTR/RTL × text 1.0/2.0 (PLAN §19 Phase 1 item 8).
void main() {
  const shot = Key('golden.shot');

  for (final (name, build) in GallerySamples.sections) {
    for (final variant in goldenVariants) {
      testWidgets('$name ${variant.fileName}', skip: skipGoldens, (
        tester,
      ) async {
        applyGoldenWindow(tester, variant, size: const Size(400, 1600));
        final locale = variant.rtl ? AppLocales.urdu : AppLocales.english;

        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: locale,
            supportedLocales: AppLocales.supported,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: buildAppTheme(
              brightness: Brightness.light,
              languageCode: locale.languageCode,
            ),
            darkTheme: buildAppTheme(
              brightness: Brightness.dark,
              languageCode: locale.languageCode,
            ),
            home: Scaffold(
              body: Align(
                alignment: AlignmentDirectional.topStart,
                child: RepaintBoundary(
                  key: shot,
                  child: Builder(
                    // Material, not ColoredBox: list tiles paint ink on it.
                    builder: (context) => Material(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.all(16),
                        child: SizedBox(
                          width: 368,
                          child: build(urdu: variant.rtl),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectGolden(
          tester,
          find.byKey(shot),
          'components/${goldenSlug(name)}/${variant.fileName}.png',
        );
      });
    }
  }
}
