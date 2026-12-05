import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/design_system/components/amount_text.dart';
import 'package:kitaab/dev/gallery/component_gallery.dart';
import 'package:kitaab/dev/gallery/gallery_samples.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/component_app.dart';
import '../helpers/test_app.dart';

/// The dev-only component gallery (PLAN §19 Phase 1 item 8).
void main() {
  Future<void> openGallery(WidgetTester tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more.gallery')));
    await tester.pumpAndSettle();
  }

  testWidgets('opens from the More tab in the dev flavor', (tester) async {
    await openGallery(tester);

    expect(find.byType(ComponentGallery), findsOneWidget);
  });

  testWidgets('every section renders in every combination without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await openGallery(tester);

    for (final dark in [false, true]) {
      for (final rtl in [false, true]) {
        for (final large in [false, true]) {
          Future<void> setChip(String key, {required bool on}) async {
            final chip = tester.widget<FilterChip>(find.byKey(Key(key)));
            if (chip.selected != on) {
              await tester.tap(find.byKey(Key(key)));
              await tester.pumpAndSettle();
            }
          }

          await setChip('gallery.dark', on: dark);
          await setChip('gallery.rtl', on: rtl);
          await setChip('gallery.largeText', on: large);
          final where = 'dark $dark, rtl $rtl, 2x text $large';

          // Step through the whole list from the top, so every section is
          // built and laid out. The gallery's own list, not the scroll views
          // inside some sections.
          final list = find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first;
          final position = tester.state<ScrollableState>(list).position
            ..jumpTo(0);
          await tester.pumpAndSettle();
          while (true) {
            expect(
              tester.takeException(),
              isNull,
              reason: '$where, at ${position.pixels.round()} px',
            );
            if (position.pixels >= position.maxScrollExtent) {
              break;
            }
            position.jumpTo(
              (position.pixels + 400).clamp(0, position.maxScrollExtent),
            );
            await tester.pumpAndSettle();
          }
        }
      }
    }
  });

  testWidgets('the AmountText samples show no paisa, apart from one', (
    tester,
  ) async {
    final sample = GallerySamples.sections
        .firstWhere((section) => section.$1 == 'AmountText')
        .$2;
    await pumpComponent(
      tester,
      SingleChildScrollView(child: sample(urdu: false)),
    );

    final texts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(AmountText),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data!)
        .toList();
    final withPaisa = texts.where(RegExp(r'\.\d\d$').hasMatch).toList();
    // The default (SPEC F33), and one sample where the user turned paisa on.
    expect(withPaisa, hasLength(1));
    // An expense: red with the expense icon, so it carries the minus sign too
    // (owner's golden review, 2026-12-05).
    expect(withPaisa.single, '\u2212Rs\u00a01,250.75');
    expect(texts.where((text) => text.endsWith('12,34,567')), hasLength(1));
  });

  testWidgets('other flavors have neither the route nor the More entry', (
    tester,
  ) async {
    final container = await pumpApp(
      tester,
      config: AppConfig(
        flavor: Flavor.prod,
        apiBaseUrl: Uri.parse('https://api.example.org'),
      ),
    );
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('more.gallery')), findsNothing);

    container.read(appRouterProvider).go(Routes.gallery);
    await tester.pumpAndSettle();
    expect(find.byType(ComponentGallery), findsNothing);
  });
}
