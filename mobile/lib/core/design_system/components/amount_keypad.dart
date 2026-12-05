import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/money_display.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:material_ui/material_ui.dart';

/// A key on the [AmountKeypad].
enum KeypadKey {
  digit0,
  digit1,
  digit2,
  digit3,
  digit4,
  digit5,
  digit6,
  digit7,
  digit8,
  digit9,
  decimal,
  plus,
  minus,
  times,
  divide,
  delete,
}

/// The amount keypad (PLAN §12.4): digits, the four operators, delete and an
/// optional decimal key. Keys are at least 48 dp, give a light haptic tap,
/// and always lay out left to right with Western digits, as calculators do,
/// also in Urdu. The entry screen (Phase 4) turns key presses into an amount.
class AmountKeypad extends StatelessWidget {
  const new({
    required this.onKey,
    required this.currency,
    this.decimals,
    super.key,
  });

  final ValueChanged<KeypadKey> onKey;

  /// The currency being entered.
  final Currency currency;

  /// The user's decimals setting for [currency]; null means the default
  /// ([defaultShowsDecimals]: off for PKR). PLAN §12.4: "." is hidden when
  /// decimals are off.
  final bool? decimals;

  /// Never for a currency without minor units, whatever the setting.
  bool get _showDecimal =>
      currency.exponent > 0 && (decimals ?? defaultShowsDecimals(currency));

  static const List<List<KeypadKey>> _rows = [
    [KeypadKey.digit7, KeypadKey.digit8, KeypadKey.digit9, KeypadKey.divide],
    [KeypadKey.digit4, KeypadKey.digit5, KeypadKey.digit6, KeypadKey.times],
    [KeypadKey.digit1, KeypadKey.digit2, KeypadKey.digit3, KeypadKey.minus],
    [KeypadKey.decimal, KeypadKey.digit0, KeypadKey.delete, KeypadKey.plus],
  ];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in _rows)
            Row(
              children: [
                for (final key in row)
                  Expanded(
                    child: key == KeypadKey.decimal && !_showDecimal
                        ? const SizedBox(height: AppSpacing.touchTarget + 8)
                        : _KeyButton(keypadKey: key, onKey: onKey),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const new({required this.keypadKey, required this.onKey});

  final KeypadKey keypadKey;
  final ValueChanged<KeypadKey> onKey;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final l10n = context.l10n;
    final style = AppTextStyles.of(context).amountLarge
        .copyWith(fontSize: 24, height: 1.2, color: colors.onSurface);
    final isOperator = keypadKey.index >= KeypadKey.plus.index;
    final (Widget face, String? label) = switch (keypadKey) {
      KeypadKey.decimal => (Text('.', style: style), l10n.keypadDecimal),
      KeypadKey.plus => (const Icon(LucideIcons.plus), l10n.keypadPlus),
      KeypadKey.minus => (const Icon(LucideIcons.minus), l10n.keypadMinus),
      KeypadKey.times => (const Icon(LucideIcons.x), l10n.keypadTimes),
      KeypadKey.divide => (const Icon(LucideIcons.divide), l10n.keypadDivide),
      KeypadKey.delete => (const Icon(LucideIcons.delete), l10n.keypadDelete),
      _ => (Text('${keypadKey.index}', style: style), null),
    };
    return Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.xs),
      child: Semantics(
        button: true,
        label: label ?? '${keypadKey.index}',
        excludeSemantics: true,
        child: Material(
          color: isOperator ? colors.primaryContainer : colors.surfaceContainer,
          borderRadius: AppRadius.card,
          child: InkWell(
            key: Key('keypad.${keypadKey.name}'),
            borderRadius: AppRadius.card,
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              onKey(keypadKey);
            },
            child: SizedBox(
              height: AppSpacing.touchTarget + 8,
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: isOperator
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                  child: face,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
