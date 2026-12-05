import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/components/amount_text.dart';
import 'package:kitaab/core/design_system/components/list_items.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/dev/gallery/gallery_samples.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/component_app.dart';
import '../../helpers/real_fonts.dart';

const _pkr = Currency(
  code: 'PKR',
  exponent: 2,
  symbol: 'Rs',
  name: 'Pakistani Rupee',
);

Money _rs(int rupees) => Money.of(rupees * 100, _pkr);

const _nbsp = '\u00a0';
const _minus = '−';

/// A phone's width in dp: the narrow end of the phones the app targets.
const double _phone = 360;

/// How much shrink-to-fit scaled [text] down: painted width over laid-out
/// width (1 = full size).
double _paintedScale(WidgetTester tester, Finder text) {
  final painted = tester.getBottomRight(text).dx - tester.getTopLeft(text).dx;
  return painted.abs() / tester.getSize(text).width;
}

/// Amount layout with the app's real fonts (Inter, Nastaliq, Lucide): widths
/// decide whether an amount fits, and the test font's full-em glyphs would
/// make every amount far too wide.
void main() {
  setUpAll(loadRealFonts);

  group('TransactionRow amount', () {
    final title = find.text('Groceries');

    Future<void> pumpRow(
      WidgetTester tester, {
      required double textScale,
      required Money amount,
      DigitGrouping grouping = DigitGrouping.international,
      bool urdu = false,
    }) => pumpComponent(
      tester,
      SizedBox(
        width: _phone,
        // In a list, as on the screens: a row's height follows its content.
        child: ListView(
          shrinkWrap: true,
          children: [
            TransactionRow(
              icon: LucideIcons.shopping_basket,
              title: 'Groceries',
              subtitle: 'Cash',
              amount: amount,
              kind: AmountKind.expense,
              // Paisa on (MoneyFormatOptions' own default): the widest case.
              amountOptions: MoneyFormatOptions(grouping: grouping),
            ),
          ],
        ),
      ),
      textScale: textScale,
      urdu: urdu,
    );

    bool besideTitle(WidgetTester tester, Finder amount) =>
        tester.getTopLeft(amount).dy < tester.getBottomLeft(title).dy;

    void expectOwnLineAtEnd(WidgetTester tester, {required bool rtl}) {
      final row = tester.getRect(find.byType(TransactionRow));
      final amount = tester.getRect(find.byType(AmountText));
      expect(amount.top, greaterThanOrEqualTo(tester.getRect(title).bottom));
      expect(
        amount.top,
        greaterThanOrEqualTo(tester.getRect(find.text('Cash')).bottom),
      );
      if (rtl) {
        expect(amount.left, closeTo(row.left + AppSpacing.gutter, 0.5));
      } else {
        expect(amount.right, closeTo(row.right - AppSpacing.gutter, 0.5));
      }
    }

    testWidgets('a typical amount at 1x on a phone: beside the title, '
        'full size', (tester) async {
      await pumpRow(tester, textScale: 1, amount: _rs(-1250));

      final amount = find.text('${_minus}Rs${_nbsp}1,250.00');
      expect(besideTitle(tester, amount), isTrue);
      expect(_paintedScale(tester, amount), closeTo(1, 0.001));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a lakh at 1x on a phone: beside the title, full size', (
      tester,
    ) async {
      await pumpRow(
        tester,
        textScale: 1,
        amount: _rs(-125000),
        grouping: DigitGrouping.southAsian,
      );

      final amount = find.text('${_minus}Rs${_nbsp}1,25,000.00');
      expect(besideTitle(tester, amount), isTrue);
      expect(_paintedScale(tester, amount), closeTo(1, 0.001));
    });

    testWidgets('beside the amount, the title keeps at least 40% of space', (
      tester,
    ) async {
      // The widest amount here that stays beside the title.
      await pumpRow(
        tester,
        textScale: 1,
        amount: _rs(-125000),
        grouping: DigitGrouping.southAsian,
      );

      const free = _phone - 2 * AppSpacing.gutter - 40 - 2 * AppSpacing.md;
      final column = tester.getSize(
        find.ancestor(of: title, matching: find.byType(Column)).first,
      );
      expect(column.width, greaterThanOrEqualTo(free * 0.4));
    });

    testWidgets('ten lakh at 1x on a phone: its own line, full size', (
      tester,
    ) async {
      await pumpRow(
        tester,
        textScale: 1,
        amount: _rs(-1250000),
        grouping: DigitGrouping.southAsian,
      );

      final amount = find.text('${_minus}Rs${_nbsp}12,50,000.00');
      expect(_paintedScale(tester, amount), closeTo(1, 0.001));
      expectOwnLineAtEnd(tester, rtl: false);
    });

    testWidgets('at 2x: its own line, full size, at the end', (tester) async {
      await pumpRow(tester, textScale: 2, amount: _rs(-1250));

      final amount = find.text('${_minus}Rs${_nbsp}1,250.00');
      expect(_paintedScale(tester, amount), closeTo(1, 0.001));
      expectOwnLineAtEnd(tester, rtl: false);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at 2x in Urdu: its own line, at the end (the left)', (
      tester,
    ) async {
      await pumpRow(tester, textScale: 2, amount: _rs(-1250), urdu: true);

      final amount = find.text('${_minus}Rs${_nbsp}1,250.00');
      expect(_paintedScale(tester, amount), closeTo(1, 0.001));
      expectOwnLineAtEnd(tester, rtl: true);
    });

    testWidgets('wider than the whole row: shrinks to fit, as a last resort', (
      tester,
    ) async {
      await pumpRow(tester, textScale: 2, amount: _rs(-9000000000));

      final amount = find.text('${_minus}Rs${_nbsp}9,000,000,000.00');
      expect(_paintedScale(tester, amount), lessThan(1));
      final row = tester.getRect(find.byType(TransactionRow));
      final shown = tester.getRect(find.byType(AmountText));
      expect(shown.left, greaterThanOrEqualTo(row.left + AppSpacing.gutter));
      expect(shown.right, lessThanOrEqualTo(row.right - AppSpacing.gutter));
      expect(tester.takeException(), isNull);
    });
  });

  group('StatTile amount', () {
    const income = '+Rs${_nbsp}185,000';

    Future<void> pumpTile(WidgetTester tester, {required double width}) =>
        pumpComponent(
          tester,
          SizedBox(
            width: width,
            child: StatTile(
              label: 'Income',
              amount: _rs(185000),
              kind: AmountKind.income,
            ),
          ),
          textScale: 2,
        );

    testWidgets('at 2x, full size when it fits the tile', (tester) async {
      // A tile across a phone, inside the screen's gutters.
      await pumpTile(tester, width: _phone - 2 * AppSpacing.gutter);

      expect(_paintedScale(tester, find.text(income)), closeTo(1, 0.001));
      expect(tester.takeException(), isNull);
    });

    testWidgets('at 2x, shrinks only when wider than the tile', (tester) async {
      // Half a phone: the case the Phase 2 home screen must avoid by
      // stacking its tiles at large text sizes.
      await pumpTile(tester, width: 160);

      expect(_paintedScale(tester, find.text(income)), lessThan(1));
      final tile = tester.getRect(find.byType(StatTile));
      final shown = tester.getRect(find.byType(AmountText));
      expect(shown.left, greaterThanOrEqualTo(tile.left));
      expect(shown.right, lessThanOrEqualTo(tile.right));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('StatTile.naturalWidth is exactly what its amount needs', (
    tester,
  ) async {
    late double natural;
    await pumpComponent(
      tester,
      Builder(
        builder: (context) {
          natural = StatTile(
            label: 'Income',
            amount: _rs(185000),
            kind: AmountKind.income,
          ).naturalWidth(context);
          return const SizedBox();
        },
      ),
      textScale: 2,
    );

    Future<double> scaleAt(double width) async {
      await pumpComponent(
        tester,
        SizedBox(
          width: width,
          child: StatTile(
            label: 'Income',
            amount: _rs(185000),
            kind: AmountKind.income,
          ),
        ),
        textScale: 2,
      );
      return _paintedScale(tester, find.text('+Rs${_nbsp}185,000'));
    }

    expect(await scaleAt(natural.ceilToDouble()), closeTo(1, 0.001));
    expect(await scaleAt(natural - 2), lessThan(1));
  });

  group('gallery StatTile sample', () {
    final sample = GallerySamples.sections
        .firstWhere((section) => section.$1 == 'StatTile')
        .$2;

    Future<void> pumpSample(
      WidgetTester tester, {
      required double width,
      required double textScale,
    }) => pumpComponent(
      tester,
      SizedBox(width: width, child: sample(urdu: false)),
      textScale: textScale,
    );

    void expectFullSize(WidgetTester tester) {
      for (final text in ['+Rs${_nbsp}185,000', '${_minus}Rs${_nbsp}64,250']) {
        expect(_paintedScale(tester, find.text(text)), closeTo(1, 0.001));
      }
    }

    testWidgets('at 2x on a phone: one tile per row, amounts full size', (
      tester,
    ) async {
      await pumpSample(
        tester,
        width: _phone - 2 * AppSpacing.gutter,
        textScale: 2,
      );

      final tiles = find.byType(StatTile);
      expect(
        tester.getRect(tiles.at(1)).top,
        greaterThanOrEqualTo(tester.getRect(tiles.at(0)).bottom),
      );
      expectFullSize(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('when both amounts fit: side by side, full size', (
      tester,
    ) async {
      await pumpSample(tester, width: 600, textScale: 1);

      final tiles = find.byType(StatTile);
      expect(tester.getRect(tiles.at(1)).top, tester.getRect(tiles.at(0)).top);
      expectFullSize(tester);
    });
  });
}
