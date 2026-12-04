import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:material_ui/material_ui.dart';

/// What an amount means, shown by color **and** icon and sign, never color
/// alone (PLAN §12).
enum AmountKind {
  neutral,

  /// Money in: green, ↙ icon, '+' sign.
  income,

  /// Money out: red, ↗ icon, '−' sign (the amount is passed negative).
  expense,

  /// Between own accounts: muted, ⇄ icon.
  transfer,
}

enum AmountSize {
  /// Rows and tiles.
  regular,

  /// The entry screen.
  large,

  /// The home total.
  display,
}

/// An amount (PLAN §12.4): formatted by [formatMoney], tabular figures, kind
/// color and icon, a privacy mask, shrink-to-fit on one line, and always laid
/// out left to right, even inside Urdu.
class AmountText extends StatelessWidget {
  const new(
    this.money, {
    this.kind = AmountKind.neutral,
    this.size = AmountSize.regular,
    this.options = const MoneyFormatOptions(),
    this.hidden = false,
    super.key,
  });

  final Money money;
  final AmountKind kind;
  final AmountSize size;

  /// Grouping, symbol and decimals come from the user's settings.
  final MoneyFormatOptions options;

  /// Privacy mode: shows `Rs ••••`.
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final styles = AppTextStyles.of(context);
    final color = switch (kind) {
      AmountKind.neutral => colors.onSurface,
      AmountKind.income => colors.income,
      AmountKind.expense => colors.expense,
      AmountKind.transfer => colors.onSurfaceVariant,
    };
    final icon = switch (kind) {
      AmountKind.neutral => null,
      AmountKind.income => LucideIcons.arrow_down_left,
      AmountKind.expense => LucideIcons.arrow_up_right,
      AmountKind.transfer => LucideIcons.arrow_left_right,
    };
    final style = switch (size) {
      AmountSize.regular => styles.amount,
      AmountSize.large => styles.amountLarge,
      AmountSize.display => styles.amountDisplay,
    }.copyWith(color: color);

    final text = hidden
        ? '${options.symbol ?? money.currency.symbol}\u00a0••••'
        : formatMoney(
            money,
            MoneyFormatOptions(
              grouping: options.grouping,
              symbol: options.symbol,
              decimals: options.decimals,
              sign: kind == AmountKind.income
                  ? SignDisplay.always
                  : options.sign,
            ),
          );

    return Semantics(
      label: hidden ? context.l10n.amountHidden : text,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerEnd,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            if (icon != null) ...[
              Icon(icon, size: style.fontSize! * 0.8, color: color),
              const SizedBox(width: AppSpacing.xs),
            ],
            Text(
              text,
              style: style,
              maxLines: 1,
              softWrap: false,
              textDirection: TextDirection.ltr,
            ),
          ],
        ),
      ),
    );
  }
}
