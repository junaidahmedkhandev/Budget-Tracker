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
/// At the default text size and below, the amount sits beside the text and
/// shrinks to fit its third of the row. At larger text sizes it is never
/// shrunk below the user's size: when it doesn't fit beside the text, it gets
/// its own line, aligned to the end, across the row's full width. (It shrinks
/// only if even that line is too narrow.) The row measures its width with a
/// [LayoutBuilder], so don't place it where intrinsic sizes are asked for
/// (IntrinsicHeight, IntrinsicWidth).
class TransactionRow extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.amount,
    required this.kind,
    this.subtitle,
    this.pending = false,
    this.hasAttachment = false,
    this.amountOptions = const MoneyFormatOptions(),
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
  final MoneyFormatOptions amountOptions;
  final bool hidden;
  final VoidCallback? onTap;

  /// Whether the amount moves to its own line: only above the default text
  /// size, and only when at that size it's wider than its third of a row
  /// [width] wide (the space inside the padding).
  static bool _amountGetsOwnLine(
    BuildContext context,
    AmountText amount,
    double width,
  ) {
    final fontSize = AppTextStyles.of(context).amount.fontSize!;
    if (MediaQuery.textScalerOf(context).scale(fontSize) <= fontSize) {
      return false;
    }
    // The side-by-side row: the leading icon and two gaps are fixed; the
    // text takes flex 2 and the amount at most flex 1 of what's left.
    final free = width - 2 * _leadingRadius - 2 * AppSpacing.md;
    return amount.naturalWidth(context) > free / 3;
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
                    size: 16,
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
                  // The text gets two thirds; the amount shrinks to fit the
                  // rest.
                  Expanded(flex: 2, child: details),
                  const SizedBox(width: AppSpacing.md),
                  Flexible(child: amountText),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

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
        Icon(icon, size: 14, color: colors.warning),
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
class StatTile extends StatelessWidget {
  const new({
    required this.label,
    required this.amount,
    this.kind = AmountKind.neutral,
    this.amountOptions = const MoneyFormatOptions(),
    this.hidden = false,
    super.key,
  });

  final String label;
  final Money amount;
  final AmountKind kind;
  final MoneyFormatOptions amountOptions;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(AppSpacing.lg),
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
              child: AmountText(
                amount,
                kind: kind,
                options: amountOptions,
                hidden: hidden,
              ),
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
