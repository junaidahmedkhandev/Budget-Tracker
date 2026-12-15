import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:material_ui/material_ui.dart';

import 'contrast_test.dart' show contrast;

/// The bottom navigation's icons, as they are really drawn, against what is
/// behind them (stop C, F2): 3:1 for icons that carry meaning (WCAG 1.4.11).
void main() {
  const icons = [LucideIcons.house, LucideIcons.plus, LucideIcons.ellipsis];

  for (final brightness in Brightness.values) {
    for (final selected in [0, 2]) {
      testWidgets('${brightness.name}: every icon reaches 3:1 with tab '
          '$selected selected', (tester) async {
        final theme = buildAppTheme(brightness: brightness, languageCode: 'en');
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              bottomNavigationBar: AppBottomNav(
                selectedIndex: selected,
                onSelected: (_) {},
                destinations: [
                  for (final (index, icon) in icons.indexed)
                    AppNavDestination(
                      icon: icon,
                      label: '$index',
                      isAdd: index == 1,
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final bar = theme.navigationBarTheme;
        for (final (index, icon) in icons.indexed) {
          // The icon as painted: its glyph's own style.
          final painted = tester.widget<RichText>(
            find.descendant(
              of: find.byIcon(icon).hitTestable(),
              matching: find.byType(RichText),
            ),
          );
          final color = painted.text.style!.color!;
          final behind = index == 1
              ? theme.colorScheme.primary
              : index == selected
              ? bar.indicatorColor!
              : bar.backgroundColor!;
          final ratio = contrast(color, behind);
          debugPrint(
            '${brightness.name} tab $index: $color on $behind = $ratio',
          );
          expect(ratio, greaterThanOrEqualTo(3), reason: 'tab $index');
        }
      });
    }
  }
}
