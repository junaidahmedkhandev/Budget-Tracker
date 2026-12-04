import 'dart:math' as math;

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/money_display.dart';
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
    this.options,
    this.hidden = false,
    super.key,
  });

  /// The kind icon never gets smaller than this, even at small text sizes:
  /// below it the arrow is too small to back up the color for color-blind
  /// users (PLAN §12).
  static const double minIconSize = 16;

  /// The kind icon is as big as the amount's font size at the user's text
  /// size (16 px at 1×, 32 px at 2× for a regular amount), so it grows with
  /// the text; never below [minIconSize]. Not the line height: a 24 px icon
  /// beside 16 px digits looks heavier than the number.
  static double iconSizeFor(TextStyle style, TextScaler textScaler) =>
      math.max(minIconSize, textScaler.scale(style.fontSize!));

  final Money money;
  final AmountKind kind;
  final AmountSize size;

  /// Grouping, symbol and decimals come from the user's settings. When a
  /// screen passes none, the currency's defaults apply
  /// ([defaultMoneyFormatOptions]: no paisa for PKR, SPEC F33).
  final MoneyFormatOptions? options;

  /// Privacy mode: shows `Rs ••••`.
  final bool hidden;

  /// The width this amount takes at the user's text size before any
  /// shrink-to-fit, so a layout can give it its own line instead of letting
  /// it shrink (TransactionRow at large text sizes).
  double naturalWidth(BuildContext context) {
    final resolved = _resolve(context);
    final painter = TextPainter(
      text: TextSpan(
        text: resolved.text,
        style: DefaultTextStyle.of(context).style.merge(resolved.style),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final textWidth = painter.width;
    painter.dispose();
    final icon = resolved.icon == null
        ? 0.0
        : resolved.iconSize + AppSpacing.xs;
    return icon + textWidth;
  }

  ({String text, TextStyle style, IconData? icon, double iconSize}) _resolve(
    BuildContext context,
  ) {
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

    final options = this.options ?? defaultMoneyFormatOptions(money.currency);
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
    return (
      text: text,
      style: style,
      icon: icon,
      iconSize: iconSizeFor(style, MediaQuery.textScalerOf(context)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolve(context);
    final icon = resolved.icon;

    return Semantics(
      label: hidden ? context.l10n.amountHidden : resolved.text,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerEnd,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            if (icon != null) ...[
              Icon(icon, size: resolved.iconSize, color: resolved.style.color),
              const SizedBox(width: AppSpacing.xs),
            ],
            Text(
              resolved.text,
              style: resolved.style,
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
