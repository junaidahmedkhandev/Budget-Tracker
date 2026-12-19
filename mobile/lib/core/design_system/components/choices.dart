import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/components/app_icon.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:material_ui/material_ui.dart';

/// One option of a single choice (PLAN §12.4): a radio mark, a title and an
/// optional subtitle, such as a language or a number format with its
/// sample. The whole row is the tap target; screen readers hear it as one
/// option of a group, selected or not.
class ChoiceTile extends StatelessWidget {
  const new({
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // One node: the state and the group on the ListTile's own label and tap.
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        button: true,
        child: ListTile(
          minTileHeight: AppSpacing.rowHeight,
          leading: AppIcon(
            selected ? LucideIcons.circle_dot : LucideIcons.circle,
            color: selected ? colors.primary : colors.onSurfaceVariant,
          ),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle!),
          selected: selected,
          onTap: onTap,
        ),
      ),
    );
  }
}

/// A short status in a screen's header with an icon and text, never color
/// alone (PLAN §11.1, §12.4): for example "Not backed up". Tapping it
/// explains and offers what to do. It keeps a 48 dp tap target.
class HeaderChip extends StatelessWidget {
  const new({
    required this.icon,
    required this.label,
    required this.onTap,
    this.warning = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// In the warning color, for something the user should act on.
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final color = warning ? colors.warning : colors.onSurfaceVariant;
    return Semantics(
      button: true,
      label: label,
      // The InkWell's own semantics are excluded with the text, so the
      // tap is given here.
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.card,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacing.sm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.of(context).caption
                        .copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
