import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// A screen or section with nothing to show (PLAN §12.4).
class EmptyState extends StatelessWidget {
  const new({
    required this.message,
    this.icon = LucideIcons.inbox,
    this.action,
    super.key,
  });

  final String message;
  final IconData icon;

  /// An optional next step, for example "Add a transaction".
  final Widget? action;

  @override
  Widget build(BuildContext context) => _StateLayout(
    icon: icon,
    iconColor: AppColors.of(context).onSurfaceVariant,
    message: message,
    action: action,
  );
}

/// Something failed to load (PLAN §12.4), with Try again.
class ErrorState extends StatelessWidget {
  const new({required this.message, this.onRetry, super.key});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => _StateLayout(
    icon: LucideIcons.triangle_exclamation_point,
    iconColor: AppColors.of(context).error,
    message: message,
    action: onRetry == null
        ? null
        : OutlinedButton(
            onPressed: onRetry,
            child: Text(context.l10n.stateErrorRetry),
          ),
  );
}

class _StateLayout extends StatelessWidget {
  const new({
    required this.icon,
    required this.iconColor,
    required this.message,
    this.action,
  });

  final IconData icon;
  final Color iconColor;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: iconColor),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.of(context).body
                  .copyWith(color: colors.onSurface),
            ),
            if (action != null) ...[
              const SizedBox(height: AppSpacing.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Placeholder blocks while content loads (PLAN §12.4). Static, with no
/// shimmer, so it costs nothing on a slow phone and respects reduce motion.
class Skeleton extends StatelessWidget {
  const new({this.lines = 3, super.key});

  final int lines;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      label: context.l10n.stateLoading,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < lines; i++)
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  vertical: AppSpacing.xs,
                ),
                child: FractionallySizedBox(
                  widthFactor: i.isEven ? 0.9 : 0.6,
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    height: 14,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(AppRadius.xs),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
