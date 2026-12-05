import 'dart:math' as math;

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/components/amount_text.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:material_ui/material_ui.dart';

/// A category in the category grid (PLAN §12.4): an icon and a name of up to
/// two lines, tested with the longest Urdu names.
///
/// Its height follows its text: place it where it can grow (a wrap or a row
/// of equal-height cells), not in a fixed-aspect grid cell, so 200% text and
/// Nastaliq fit (PLAN §12.2).
class CategoryTile extends StatelessWidget {
  const new({
    required this.icon,
    required this.name,
    required this.onTap,
    this.selected = false,
    super.key,
  });

  final IconData icon;
  final String name;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final styles = AppTextStyles.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.card,
          side: selected
              ? BorderSide(color: colors.primary, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: AppRadius.card,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.touchTarget + AppSpacing.xxxl,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.all(AppSpacing.sm),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    color: selected
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    name,
                    style: styles.caption.copyWith(
                      color: selected
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A transaction in a list (PLAN §12.4): icon, title (payee or category),
/// subtitle (account · note), amount, and pending and receipt badges.
///
/// The amount is never shrunk below the user's text size if it can fit: it
/// takes its natural width beside the text, and the text takes the rest. When
/// that would leave the text less than 40% of the space after the leading
/// icon and gaps, the amount gets its own line instead, aligned to the end,
/// across the row's full width. It shrinks only as a last resort, when it's
/// wider than the whole row. This holds at every text size. The row measures
/// its width with a [LayoutBuilder], so don't place it where intrinsic sizes
/// are asked for (IntrinsicHeight, IntrinsicWidth).
class TransactionRow extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.amount,
    required this.kind,
    this.subtitle,
    this.pending = false,
    this.hasAttachment = false,
    this.amountOptions,
    this.hidden = false,
    this.onTap,
    super.key,
  });

  static const double _leadingRadius = 20;

  final IconData icon;
  final String title;
  final String? subtitle;
  final Money amount;
  final AmountKind kind;
  final bool pending;
  final bool hasAttachment;
  final MoneyFormatOptions? amountOptions;
  final bool hidden;
  final VoidCallback? onTap;

  /// Beside the amount, the text keeps at least this share of the space
  /// after the leading icon and the two gaps. 40% rather than half, so that
  /// typical amounts stay on one line on a 360 dp phone at 1× (owner,
  /// 2026-12-05).
  static const double _minTextShare = 0.4;

  /// Whether the amount moves to its own line in a row [width] wide (the
  /// space inside the padding): when, at the user's text size, it would leave
  /// the text less than [_minTextShare] of the free space.
  static bool _amountGetsOwnLine(
    BuildContext context,
    AmountText amount,
    double width,
  ) {
    final free = width - 2 * _leadingRadius - 2 * AppSpacing.md;
    return amount.naturalWidth(context) > free * (1 - _minTextShare);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final styles = AppTextStyles.of(context);
    final l10n = context.l10n;

    final leading = CircleAvatar(
      radius: _leadingRadius,
      backgroundColor: colors.surfaceContainer,
      child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: styles.body.copyWith(color: colors.onSurface),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            style: styles.bodySmall.copyWith(color: colors.onSurfaceVariant),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        if (pending || hasAttachment)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (pending)
                _Badge(icon: LucideIcons.clock, text: l10n.badgePending),
              if (hasAttachment)
                Semantics(
                  label: l10n.badgeAttachment,
                  child: Icon(
                    LucideIcons.paperclip,
                    size: _badgeIconSize(context, 16),
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
      ],
    );
    final amountText = AmountText(
      amount,
      kind: kind,
      options: amountOptions,
      hidden: hidden,
    );

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.rowHeight),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.gutter,
            vertical: AppSpacing.sm,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (_amountGetsOwnLine(
                context,
                amountText,
                constraints.maxWidth,
              )) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        leading,
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: details),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: amountText,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  leading,
                  const SizedBox(width: AppSpacing.md),
                  // The amount takes its natural width (it fits, so it isn't
                  // shrunk); the text takes the rest.
                  Expanded(child: details),
                  const SizedBox(width: AppSpacing.md),
                  amountText,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A badge icon's size: [base] at 1×, growing with the user's text size like
/// AmountText's kind icon, so it stays readable beside its text at 200%;
/// never smaller than [base].
double _badgeIconSize(BuildContext context, double base) =>
    math.max(base, MediaQuery.textScalerOf(context).scale(base));

class _Badge extends StatelessWidget {
  const new({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: _badgeIconSize(context, 14), color: colors.warning),
        const SizedBox(width: AppSpacing.xxs),
        // Flexible: at large text sizes the badge wraps instead of overflowing.
        Flexible(
          child: Text(
            text,
            style: AppTextStyles.of(context).caption
                .copyWith(color: colors.warning),
          ),
        ),
      ],
    );
  }
}

/// A label and an amount, for home and report summaries (PLAN §12.4).
///
/// The amount gets the tile's full width and shrinks only when it's wider
/// than the tile. Tiles placed side by side must check [naturalWidth] and
/// stack one per row when a tile would be narrower (the component gallery
/// does; the Phase 2 home screen must too).
class StatTile extends StatelessWidget {
  const new({
    required this.label,
    required this.amount,
    this.kind = AmountKind.neutral,
    this.amountOptions,
    this.hidden = false,
    super.key,
  });

  final String label;
  final Money amount;
  final AmountKind kind;
  final MoneyFormatOptions? amountOptions;
  final bool hidden;

  static const double _padding = AppSpacing.lg;

  AmountText get _amountText =>
      AmountText(amount, kind: kind, options: amountOptions, hidden: hidden);

  /// The width this tile needs to show its amount at full size at the user's
  /// text size: the amount, the padding and the card's margin.
  double naturalWidth(BuildContext context) {
    final margin =
        Theme.of(context).cardTheme.margin ?? const EdgeInsets.all(4);
    return _amountText.naturalWidth(context) + 2 * _padding + margin.horizontal;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(_padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTextStyles.of(context).bodySmall
                  .copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _amountText,
            ),
          ],
        ),
      ),
    );
  }
}

/// Budget progress with a pace marker (PLAN §12.4). Over budget is shown by
/// a striped fill **and** a text label, never color alone. The fractions are
/// for drawing only; budget math stays in minor units (Phase 5).
class BudgetBar extends StatelessWidget {
  const new({required this.spentFraction, this.paceFraction, super.key});

  /// Spent ÷ budget; above 1 means over budget.
  final double spentFraction;

  /// Where spending is expected to be by today, 0–1.
  final double? paceFraction;

  bool get _over => spentFraction > 1;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final l10n = context.l10n;
    final fill = _over ? colors.expense : colors.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 12,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final rtl = Directionality.of(context) == TextDirection.rtl;
              return Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(AppRadius.sm),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    bottom: 0,
                    width: width * spentFraction.clamp(0, 1),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.all(
                        Radius.circular(AppRadius.sm),
                      ),
                      child: CustomPaint(
                        painter: _FillPainter(
                          color: fill,
                          striped: _over,
                          stripe: colors.surface,
                        ),
                      ),
                    ),
                  ),
                  if (paceFraction != null)
                    Positioned(
                      left: rtl ? null : width * paceFraction!.clamp(0, 1) - 1,
                      right: rtl ? width * paceFraction!.clamp(0, 1) - 1 : null,
                      top: -2,
                      bottom: -2,
                      width: 2,
                      child: Semantics(
                        label: l10n.budgetPace,
                        child: ColoredBox(color: colors.onSurface),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (_over) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.budgetOver,
            style: AppTextStyles.of(context).caption
                .copyWith(color: colors.expense),
          ),
        ],
      ],
    );
  }
}

class _FillPainter extends CustomPainter {
  new({required this.color, required this.striped, required this.stripe});

  final Color color;
  final bool striped;
  final Color stripe;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    if (!striped) {
      return;
    }
    final paint = Paint()
      ..color = stripe.withValues(alpha: 0.45)
      ..strokeWidth = 3;
    for (var x = -size.height; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_FillPainter old) =>
      old.color != color || old.striped != striped || old.stripe != stripe;
}
