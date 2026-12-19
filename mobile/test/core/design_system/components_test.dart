import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/components/amount_keypad.dart';
import 'package:kitaab/core/design_system/components/amount_text.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/choices.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/components/list_items.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/component_app.dart';

const _pkr = Currency(
  code: 'PKR',
  exponent: 2,
  symbol: 'Rs',
  name: 'Pakistani Rupee',
);

Money _rs(int rupees) => Money.of(rupees * 100, _pkr);

const _usd = Currency(
  code: 'USD',
  exponent: 2,
  symbol: r'$',
  name: 'US Dollar',
);

const _jpy = Currency(code: 'JPY', exponent: 0, symbol: '¥', name: 'Yen');

const _nbsp = '\u00a0';
const _minus = '−';

void main() {
  group('AmountText', () {
    testWidgets('income: + sign, income color and ↙ icon', (tester) async {
      await pumpComponent(
        tester,
        AmountText(_rs(1250), kind: AmountKind.income),
      );

      final text = tester.widget<Text>(find.text('+Rs${_nbsp}1,250'));
      expect(text.style!.color, AppColors.light.income);
      expect(text.style!.fontFeatures, [const FontFeature.tabularFigures()]);
      expect(find.byIcon(LucideIcons.arrow_down_left), findsOneWidget);
    });

    group('decimals when the screen passes no setting (SPEC F33)', () {
      testWidgets('PKR: no paisa', (tester) async {
        await pumpComponent(tester, AmountText(Money.of(125075, _pkr)));

        // Rounded half away from zero for display, as formatMoney does.
        expect(find.text('Rs${_nbsp}1,251'), findsOneWidget);
      });

      testWidgets('another currency with minor units: decimals on', (
        tester,
      ) async {
        await pumpComponent(tester, AmountText(Money.of(125075, _usd)));

        expect(find.text('\$${_nbsp}1,250.75'), findsOneWidget);
      });

      testWidgets('options a screen passes win: paisa on', (tester) async {
        // MoneyFormatOptions itself defaults to decimals on, so passed
        // options always carry a decimals choice.
        await pumpComponent(
          tester,
          AmountText(
            Money.of(125075, _pkr),
            options: const MoneyFormatOptions(),
          ),
        );

        expect(find.text('Rs${_nbsp}1,250.75'), findsOneWidget);
      });

      testWidgets('TransactionRow and StatTile follow the same default', (
        tester,
      ) async {
        await pumpComponent(
          tester,
          SizedBox(
            width: 360,
            child: ListView(
              shrinkWrap: true,
              children: [
                TransactionRow(
                  icon: LucideIcons.shopping_basket,
                  title: 'Groceries',
                  amount: Money.of(-125075, _pkr),
                  kind: AmountKind.expense,
                ),
                StatTile(label: 'Income', amount: Money.of(9900050, _pkr)),
              ],
            ),
          ),
        );

        expect(find.text('${_minus}Rs${_nbsp}1,251'), findsOneWidget);
        expect(find.text('Rs${_nbsp}99,001'), findsOneWidget);
      });
    });

    testWidgets('expense: − sign, expense color and ↗ icon', (tester) async {
      await pumpComponent(
        tester,
        AmountText(
          _rs(-340),
          kind: AmountKind.expense,
          options: const MoneyFormatOptions(decimals: false),
        ),
      );

      final text = tester.widget<Text>(find.text('${_minus}Rs${_nbsp}340'));
      expect(text.style!.color, AppColors.light.expense);
      expect(find.byIcon(LucideIcons.arrow_up_right), findsOneWidget);
    });

    testWidgets('transfer: muted with ⇄ icon', (tester) async {
      await pumpComponent(
        tester,
        AmountText(_rs(5000), kind: AmountKind.transfer),
      );

      expect(find.byIcon(LucideIcons.arrow_left_right), findsOneWidget);
    });

    testWidgets('privacy mode masks the amount and says so', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(tester, AmountText(_rs(98765), hidden: true));

      expect(find.text('Rs$_nbsp••••'), findsOneWidget);
      expect(find.textContaining('98'), findsNothing);
      expect(find.bySemanticsLabel('Amount hidden'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('stays left to right with Western digits inside Urdu', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        AmountText(
          _rs(1234567),
          options: const MoneyFormatOptions(
            grouping: DigitGrouping.southAsian,
            decimals: false,
          ),
        ),
        urdu: true,
      );

      final text = tester.widget<Text>(find.text('Rs${_nbsp}12,34,567'));
      expect(text.textDirection, TextDirection.ltr);
    });

    testWidgets('shrinks to fit instead of wrapping or clipping', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        SizedBox(
          width: 80,
          child: AmountText(_rs(9000000000), size: AmountSize.display),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(FittedBox), findsOneWidget);
    });

    group('kind icon size (backs up the color for color-blind users)', () {
      Future<double> iconSize(
        WidgetTester tester, {
        required double textScale,
        AmountSize size = AmountSize.regular,
      }) async {
        await pumpComponent(
          tester,
          AmountText(_rs(1250), kind: AmountKind.income, size: size),
          textScale: textScale,
        );
        return tester.getSize(find.byIcon(LucideIcons.arrow_down_left)).height;
      }

      testWidgets('matches the font size at the default text size', (
        tester,
      ) async {
        // The regular amount style is 16 px text on a 24 px line; an icon the
        // height of the line looks heavier than the digits.
        expect(await iconSize(tester, textScale: 1), 16);
      });

      testWidgets('grows with the text size', (tester) async {
        expect(await iconSize(tester, textScale: 2), 32);
      });

      testWidgets('follows the amount style', (tester) async {
        expect(
          await iconSize(tester, textScale: 1, size: AmountSize.display),
          36,
        );
        expect(
          await iconSize(tester, textScale: 2, size: AmountSize.large),
          56,
        );
      });

      testWidgets('never gets smaller than the minimum', (tester) async {
        expect(AmountText.minIconSize, 16);
        expect(await iconSize(tester, textScale: 0.5), 16);
      });
    });
  });

  group('AmountKeypad', () {
    testWidgets('reports each key, with 48 dp or larger keys', (tester) async {
      final pressed = <KeypadKey>[];
      await pumpComponent(
        tester,
        AmountKeypad(onKey: pressed.add, currency: _pkr, decimals: true),
      );

      for (final key in [
        KeypadKey.digit1,
        KeypadKey.digit0,
        KeypadKey.decimal,
        KeypadKey.plus,
        KeypadKey.delete,
      ]) {
        await tester.tap(find.byKey(Key('keypad.${key.name}')));
      }

      expect(pressed, [
        KeypadKey.digit1,
        KeypadKey.digit0,
        KeypadKey.decimal,
        KeypadKey.plus,
        KeypadKey.delete,
      ]);
      final size = tester.getSize(find.byKey(const Key('keypad.digit5')));
      expect(size.height, greaterThanOrEqualTo(AppSpacing.touchTarget));
      expect(size.width, greaterThanOrEqualTo(AppSpacing.touchTarget));
    });

    group('the decimal key (PLAN §12.4: hidden when decimals are off)', () {
      final decimalKey = find.byKey(const Key('keypad.decimal'));

      testWidgets('PKR without a setting: hidden (SPEC F33)', (tester) async {
        await pumpComponent(
          tester,
          AmountKeypad(onKey: (_) {}, currency: _pkr),
        );

        expect(decimalKey, findsNothing);
      });

      testWidgets('another currency without a setting: shown', (tester) async {
        await pumpComponent(
          tester,
          AmountKeypad(onKey: (_) {}, currency: _usd),
        );

        expect(decimalKey, findsOneWidget);
      });

      testWidgets("the user's setting wins", (tester) async {
        await pumpComponent(
          tester,
          AmountKeypad(onKey: (_) {}, currency: _usd, decimals: false),
        );

        expect(decimalKey, findsNothing);
      });

      testWidgets('never for a currency without minor units', (tester) async {
        await pumpComponent(
          tester,
          AmountKeypad(onKey: (_) {}, currency: _jpy, decimals: true),
        );

        expect(decimalKey, findsNothing);
      });
    });

    testWidgets('keeps the calculator layout in Urdu, with labels', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(
        tester,
        AmountKeypad(onKey: (_) {}, currency: _pkr),
        urdu: true,
      );

      final seven = tester.getCenter(find.byKey(const Key('keypad.digit7')));
      final nine = tester.getCenter(find.byKey(const Key('keypad.digit9')));
      expect(seven.dx, lessThan(nine.dx), reason: '7 stays on the left');
      expect(find.bySemanticsLabel('مٹائیں'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('list items', () {
    testWidgets('CategoryTile wraps a long Urdu name to two lines', (
      tester,
    ) async {
      var taps = 0;
      await pumpComponent(
        tester,
        SizedBox(
          width: 110,
          child: CategoryTile(
            icon: LucideIcons.wallet,
            name: 'موبائل لوڈ اور پیکجز',
            selected: true,
            onTap: () => taps++,
          ),
        ),
        urdu: true,
      );

      await tester.tap(find.byType(CategoryTile));
      expect(taps, 1);
      final text = tester.widget<Text>(find.text('موبائل لوڈ اور پیکجز'));
      expect(text.maxLines, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('TransactionRow shows the pending and receipt badges', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(
        tester,
        TransactionRow(
          icon: LucideIcons.shopping_basket,
          title: 'Groceries',
          subtitle: 'Cash',
          amount: _rs(-1250),
          kind: AmountKind.expense,
          pending: true,
          hasAttachment: true,
        ),
      );

      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      // The row is one tappable node, so its badges are part of its label.
      expect(find.bySemanticsLabel(RegExp('Has a receipt')), findsOneWidget);
      final height = tester.getSize(find.byType(TransactionRow)).height;
      expect(height, greaterThanOrEqualTo(AppSpacing.rowHeight));
      semantics.dispose();
    });

    // The badge icons grow with the text, like AmountText's kind icon
    // (owner's golden review, 2026-12-05), and never get smaller than their
    // size at 1×.
    for (final (scale, clock, paperclip) in const [
      (0.85, 14.0, 16.0),
      (1.0, 14.0, 16.0),
      (2.0, 28.0, 32.0),
    ]) {
      testWidgets('TransactionRow badge icons at ${scale}x text', (
        tester,
      ) async {
        await pumpComponent(
          tester,
          TransactionRow(
            icon: LucideIcons.shopping_basket,
            title: 'Groceries',
            amount: _rs(-1250),
            kind: AmountKind.expense,
            pending: true,
            hasAttachment: true,
          ),
          textScale: scale,
        );

        double sizeOf(IconData icon) =>
            tester.widget<Icon>(find.byIcon(icon)).size!;
        expect(sizeOf(LucideIcons.clock), clock);
        expect(sizeOf(LucideIcons.paperclip), paperclip);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('StatTile shows its label and amount', (tester) async {
      await pumpComponent(
        tester,
        SizedBox(
          width: 200,
          child: StatTile(
            label: 'Income',
            amount: _rs(1000),
            kind: AmountKind.income,
          ),
        ),
      );

      expect(find.text('Income'), findsOneWidget);
      expect(find.text('+Rs${_nbsp}1,000'), findsOneWidget);
    });

    testWidgets('BudgetBar says "Over budget" in text, not only in color', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        const SizedBox(
          width: 300,
          child: BudgetBar(spentFraction: 1.2, paceFraction: 0.5),
        ),
      );

      expect(find.text('Over budget'), findsOneWidget);
    });

    testWidgets('BudgetBar under budget has no warning, and a pace marker', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const SizedBox(
          width: 300,
          child: BudgetBar(spentFraction: 0.4, paceFraction: 0.5),
        ),
      );

      expect(find.text('Over budget'), findsNothing);
      expect(find.bySemanticsLabel('Expected by today'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('states', () {
    testWidgets('ErrorState retries', (tester) async {
      var retries = 0;
      await pumpComponent(
        tester,
        ErrorState(message: 'Failed', onRetry: () => retries++),
      );

      await tester.tap(find.text('Try again'));
      expect(retries, 1);
    });

    testWidgets('EmptyState shows its message and action', (tester) async {
      await pumpComponent(
        tester,
        EmptyState(
          message: 'Nothing here yet',
          action: TextButton(onPressed: () {}, child: const Text('Add')),
        ),
      );

      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
    });

    testWidgets('Skeleton is announced as loading', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const SizedBox(width: 300, child: Skeleton()),
      );

      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('SyncStatusIndicator', () {
    testWidgets('names every state in text', (tester) async {
      for (final (status, label) in [
        (SyncStatus.synced, 'Synced'),
        (SyncStatus.syncing, 'Syncing'),
        (SyncStatus.offline, 'Offline'),
        (SyncStatus.error, 'Sync problem'),
      ]) {
        await pumpComponent(tester, SyncStatusIndicator(status: status));
        expect(find.text(label), findsOneWidget, reason: status.name);
      }
    });

    testWidgets('counts waiting changes with plurals', (tester) async {
      await pumpComponent(
        tester,
        const SyncStatusIndicator(status: SyncStatus.pending, pendingCount: 1),
      );
      expect(find.text('1 change waiting'), findsOneWidget);

      await pumpComponent(
        tester,
        const SyncStatusIndicator(status: SyncStatus.pending, pendingCount: 3),
      );
      expect(find.text('3 changes waiting'), findsOneWidget);
    });

    testWidgets('icon only has a tooltip', (tester) async {
      await pumpComponent(
        tester,
        const SyncStatusIndicator(status: SyncStatus.offline, showLabel: false),
      );

      expect(find.text('Offline'), findsNothing);
      expect(find.byTooltip('Offline'), findsOneWidget);
    });
  });

  group('building blocks', () {
    testWidgets('SettingsTile chevron points the reading direction', (
      tester,
    ) async {
      final tile = SettingsTile(title: 'Language', onTap: () {});

      await pumpComponent(tester, tile);
      expect(find.byIcon(LucideIcons.chevron_right), findsOneWidget);

      await pumpComponent(tester, tile, urdu: true);
      expect(find.byIcon(LucideIcons.chevron_left), findsOneWidget);
    });

    testWidgets('SettingsSwitchTile reports changes', (tester) async {
      bool? value;
      await pumpComponent(
        tester,
        SettingsSwitchTile(
          title: 'Send crash reports',
          value: true,
          onChanged: (v) => value = v,
        ),
      );

      await tester.tap(find.byType(Switch));
      expect(value, isFalse);
    });

    testWidgets('AppTextField shows its error', (tester) async {
      await pumpComponent(
        tester,
        const SizedBox(
          width: 300,
          child: AppTextField(label: 'Name', error: 'A name is needed'),
        ),
      );

      expect(find.text('A name is needed'), findsOneWidget);
    });

    testWidgets('SectionHeader is a heading for screen readers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(tester, const SectionHeader('Settings'));

      expect(
        tester.getSemantics(find.text('Settings')),
        matchesSemantics(label: 'Settings', isHeader: true),
      );
      semantics.dispose();
    });

    testWidgets('AppBottomNav reports the tapped destination', (tester) async {
      int? selected;
      await pumpComponent(
        tester,
        AppBottomNav(
          selectedIndex: 0,
          onSelected: (i) => selected = i,
          destinations: const [
            AppNavDestination(icon: LucideIcons.house, label: 'Home'),
            AppNavDestination(
              icon: LucideIcons.plus,
              label: 'Add',
              isAdd: true,
            ),
            AppNavDestination(icon: LucideIcons.ellipsis, label: 'More'),
          ],
        ),
      );

      await tester.tap(find.text('Add'));
      expect(selected, 1);
    });
  });

  group('choices', () {
    for (final selected in [true, false]) {
      testWidgets('ChoiceTile is one option of a group, selected: $selected', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        var taps = 0;
        await pumpComponent(
          tester,
          ChoiceTile(
            title: 'Lakh and crore',
            subtitle: 'Rs 12,34,567',
            selected: selected,
            onTap: () => taps++,
          ),
        );

        expect(
          tester.getSemantics(find.byType(ChoiceTile)),
          isSemantics(
            label: 'Lakh and crore\nRs 12,34,567',
            isButton: true,
            isInMutuallyExclusiveGroup: true,
            hasCheckedState: true,
            isChecked: selected,
            hasTapAction: true,
          ),
        );
        expect(
          find.byIcon(selected ? LucideIcons.circle_dot : LucideIcons.circle),
          findsOneWidget,
        );
        await tester.tap(find.byType(ChoiceTile));
        expect(taps, 1);
        semantics.dispose();
      });
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('HeaderChip: one button with its label, 48 dp at ${scale}x', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        var taps = 0;
        await pumpComponent(
          tester,
          Align(
            child: HeaderChip(
              icon: LucideIcons.cloud_off,
              label: 'Not backed up',
              warning: true,
              onTap: () => taps++,
            ),
          ),
          textScale: scale,
        );

        expect(
          tester.getSemantics(find.byType(HeaderChip)),
          matchesSemantics(
            label: 'Not backed up',
            isButton: true,
            hasTapAction: true,
          ),
        );
        expect(
          tester.getSize(find.byType(HeaderChip)).height,
          greaterThanOrEqualTo(48),
        );
        await tester.tap(find.byType(HeaderChip));
        expect(taps, 1);
        semantics.dispose();
      });
    }
  });
}
