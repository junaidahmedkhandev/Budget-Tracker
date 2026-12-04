import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/design_system/components/amount_keypad.dart';
import 'package:kitaab/core/design_system/components/amount_text.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/components/list_items.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:material_ui/material_ui.dart';

const _pkr = Currency(
  code: 'PKR',
  exponent: 2,
  symbol: 'Rs',
  name: 'Pakistani Rupee',
);

Money _rs(int rupees) => Money.of(rupees * 100, _pkr);

/// Pumps [child] in the Sukoon theme, in English or Urdu, at [textScale] times
/// the default text size.
Future<void> pumpComponent(
  WidgetTester tester,
  Widget child, {
  bool urdu = false,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  final locale = urdu ? AppLocales.urdu : AppLocales.english;
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      locale: locale,
      supportedLocales: AppLocales.supported,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: buildAppTheme(
        brightness: brightness,
        languageCode: locale.languageCode,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

const _nbsp = '\u00a0';
const _minus = '−';

void main() {
  group('AmountText', () {
    testWidgets('income: + sign, income color and ↙ icon', (tester) async {
      await pumpComponent(
        tester,
        AmountText(_rs(1250), kind: AmountKind.income),
      );

      final text = tester.widget<Text>(find.text('+Rs${_nbsp}1,250.00'));
      expect(text.style!.color, AppColors.light.income);
      expect(text.style!.fontFeatures, [const FontFeature.tabularFigures()]);
      expect(find.byIcon(LucideIcons.arrow_down_left), findsOneWidget);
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
      Future<({double icon, double lineHeight})> measure(
        WidgetTester tester, {
        required double textScale,
        AmountSize size = AmountSize.regular,
      }) async {
        await pumpComponent(
          tester,
          AmountText(_rs(1250), kind: AmountKind.income, size: size),
          textScale: textScale,
        );
        return (
          icon: tester.getSize(find.byIcon(LucideIcons.arrow_down_left)).height,
          lineHeight: tester.getSize(find.text('+Rs${_nbsp}1,250.00')).height,
        );
      }

      testWidgets('fills the amount line at the default text size', (
        tester,
      ) async {
        final m = await measure(tester, textScale: 1);

        // The regular amount style: 16 px text on a 24 px line.
        expect(m.lineHeight, 24);
        expect(m.icon, m.lineHeight);
      });

      testWidgets('grows with the text size', (tester) async {
        final normal = await measure(tester, textScale: 1);
        final large = await measure(tester, textScale: 2);

        expect(large.lineHeight, 48);
        expect(large.icon, large.lineHeight);
        expect(large.icon, 2 * normal.icon);
      });

      testWidgets('follows the amount style', (tester) async {
        final display = await measure(
          tester,
          textScale: 1,
          size: AmountSize.display,
        );

        expect(display.icon, display.lineHeight);
        expect(display.icon, greaterThan(24));
      });

      testWidgets('never gets smaller than the minimum', (tester) async {
        final small = await measure(tester, textScale: 0.5);

        expect(small.lineHeight, 12);
        expect(small.icon, AmountText.minIconSize);
      });
    });
  });

  group('AmountKeypad', () {
    testWidgets('reports each key, with 48 dp or larger keys', (tester) async {
      final pressed = <KeypadKey>[];
      await pumpComponent(tester, AmountKeypad(onKey: pressed.add));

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

    testWidgets('hides the decimal key when asked', (tester) async {
      await pumpComponent(
        tester,
        AmountKeypad(onKey: (_) {}, showDecimal: false),
      );

      expect(find.byKey(const Key('keypad.decimal')), findsNothing);
    });

    testWidgets('keeps the calculator layout in Urdu, with labels', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(tester, AmountKeypad(onKey: (_) {}), urdu: true);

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
      expect(find.text('+Rs${_nbsp}1,000.00'), findsOneWidget);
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
}
