import 'package:flutter/rendering.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/app_material_localizations.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/real_fonts.dart';

/// The bottom navigation's labels at 360 dp, the narrowest phone PLAN §12
/// designs for, with the real fonts: each stays on one line and is never cut
/// (2C's "Transactions" wrapped to two lines).
void main() {
  setUpAll(loadRealFonts);

  for (final locale in AppLocales.supported) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('${locale.languageCode} at ${scale}x: every label on one '
          'line, uncut', (tester) async {
        tester.view
          ..physicalSize = const Size(360, 800)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final l10n = lookupAppLocalizations(locale);
        final labels = [
          l10n.navHome,
          l10n.navTransactions,
          l10n.navAdd,
          l10n.navReports,
          l10n.navMore,
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(
              brightness: Brightness.light,
              languageCode: locale.languageCode,
            ),
            locale: locale,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocales.supported,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              bottomNavigationBar: AppBottomNav(
                selectedIndex: 0,
                onSelected: (_) {},
                destinations: [
                  for (final (index, label) in labels.indexed)
                    AppNavDestination(
                      icon: LucideIcons.house,
                      label: label,
                      isAdd: index == 2,
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final fullSize =
            AppTextStyles.forLanguage(locale.languageCode).caption.fontSize! *
            (scale < 1.3 ? scale : 1.3);
        final painted = tester
            .widgetList<RichText>(
              find.descendant(
                of: find.byType(NavigationBar),
                matching: find.byType(RichText),
              ),
            )
            .where((t) => labels.contains(t.text.toPlainText()));
        expect(painted, hasLength(labels.length));

        for (final text in painted) {
          final label = text.text.toPlainText();
          final render = tester.renderObject<RenderParagraph>(
            find.byWidget(text),
          );
          final oneLine = render.getMaxIntrinsicWidth(double.infinity);
          final drawnSize = text.textScaler.scale(text.text.style!.fontSize!);
          debugPrint(
            '${locale.languageCode} ${scale}x "$label": '
            '${oneLine.toStringAsFixed(1)} of '
            '${render.constraints.maxWidth.toStringAsFixed(1)} dp at '
            '${drawnSize.toStringAsFixed(1)} px',
          );

          expect(
            oneLine,
            lessThanOrEqualTo(render.constraints.maxWidth),
            reason: '"$label" fits on one line',
          );
          expect(render.didExceedMaxLines, isFalse, reason: label);
          expect(
            drawnSize,
            greaterThanOrEqualTo(11),
            reason: '"$label" stays legible',
          );
          // Only a label too wide for its slot at Material's size is made
          // smaller.
          final atFullSize = TextPainter(
            text: TextSpan(
              text: label,
              style: text.text.style!.copyWith(fontSize: fullSize),
            ),
            textDirection: text.textDirection ?? TextDirection.ltr,
            maxLines: 1,
          )..layout();
          addTearDown(atFullSize.dispose);
          if (atFullSize.width <= render.constraints.maxWidth) {
            expect(drawnSize, closeTo(fullSize, 0.01), reason: label);
          } else {
            expect(drawnSize, lessThan(fullSize), reason: label);
          }
        }
      });
    }
  }
}
