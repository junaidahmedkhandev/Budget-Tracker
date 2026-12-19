import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/components/app_icon.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// What the sync engine is doing (PLAN §12.4). Shown with an icon and text,
/// never color alone. The engine arrives in Phase 3.
enum SyncStatus { synced, syncing, pending, offline, error }

class SyncStatusIndicator extends StatelessWidget {
  const new({
    required this.status,
    this.pendingCount = 0,
    this.showLabel = true,
    super.key,
  });

  final SyncStatus status;

  /// Changes waiting to be sent, for [SyncStatus.pending].
  final int pendingCount;

  /// Icon only (in the app bar, with the label as tooltip) or icon and text.
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final l10n = context.l10n;
    final (icon, color, label) = switch (status) {
      SyncStatus.synced => (
        LucideIcons.cloud_check,
        colors.onSurfaceVariant,
        l10n.syncSynced,
      ),
      SyncStatus.syncing => (
        LucideIcons.refresh_cw,
        colors.primary,
        l10n.syncSyncing,
      ),
      SyncStatus.pending => (
        LucideIcons.cloud_upload,
        colors.warning,
        l10n.syncPending(pendingCount),
      ),
      SyncStatus.offline => (
        LucideIcons.cloud_off,
        colors.onSurfaceVariant,
        l10n.syncOffline,
      ),
      SyncStatus.error => (
        LucideIcons.triangle_exclamation_point,
        colors.error,
        l10n.syncError,
      ),
    };
    final iconWidget = Icon(icon, size: 20, color: color);
    if (!showLabel) {
      return Tooltip(
        message: label,
        child: Semantics(label: label, child: iconWidget),
      );
    }
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget,
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              label,
              style: AppTextStyles.of(context).caption.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// A settings row (PLAN §12.4): icon, title, optional subtitle, and a chevron
/// that mirrors in RTL when it opens another screen. A [destructive] row
/// (deleting the account) has its icon and title in the theme's error color.
class SettingsTile extends StatelessWidget {
  const new({
    required this.title,
    this.icon,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.destructive = false,
    super.key,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  /// Replaces the chevron, for example with a value.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ListTile(
      minTileHeight: AppSpacing.rowHeight,
      leading: icon == null
          ? null
          : AppIcon(
              icon!,
              color: destructive ? colors.error : colors.onSurfaceVariant,
            ),
      title: Text(
        title,
        style: destructive ? TextStyle(color: colors.error) : null,
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing:
          trailing ??
          (onTap == null
              ? null
              : Icon(
                  rtl ? LucideIcons.chevron_left : LucideIcons.chevron_right,
                  color: colors.onSurfaceVariant,
                )),
      onTap: onTap,
    );
  }
}

/// A settings row with a switch.
class SettingsSwitchTile extends StatelessWidget {
  const new({
    required this.title,
    required this.value,
    required this.onChanged,
    this.icon,
    this.subtitle,
    super.key,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    secondary: icon == null
        ? null
        : AppIcon(icon!, color: AppColors.of(context).onSurfaceVariant),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    value: value,
    onChanged: onChanged,
  );
}

/// A heading above a group of rows.
class SectionHeader extends StatelessWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(
      AppSpacing.gutter,
      AppSpacing.xxl,
      AppSpacing.gutter,
      AppSpacing.sm,
    ),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTextStyles.of(context).titleSmall
            .copyWith(color: AppColors.of(context).primary),
      ),
    ),
  );
}

/// A text field with a label, helper and error text (PLAN §12.4). The money
/// field arrives with the entry screen (Phase 4).
///
/// For secrets (a password, an email link) turn off [autocorrect],
/// [enableSuggestions] and [enableIMEPersonalizedLearning], so the keyboard
/// neither suggests nor learns them. [ltr] keeps text that is always written
/// left to right (an email address, a link) in that order in Urdu too.
class AppTextField extends StatelessWidget {
  const new({
    required this.label,
    this.controller,
    this.helper,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.enableIMEPersonalizedLearning = true,
    this.ltr = false,
    this.enabled = true,
    this.suffix,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final String? helper;
  final String? error;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool obscureText;
  final bool autocorrect;
  final bool enableSuggestions;
  final bool enableIMEPersonalizedLearning;
  final bool ltr;
  final bool enabled;

  /// A button at the end of the field, for example show/hide.
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    autofillHints: autofillHints,
    obscureText: obscureText,
    autocorrect: autocorrect,
    enableSuggestions: enableSuggestions,
    enableIMEPersonalizedLearning: enableIMEPersonalizedLearning,
    enabled: enabled,
    textDirection: ltr ? TextDirection.ltr : null,
    style: AppTextStyles.of(context).body,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      errorText: error,
      helperMaxLines: 3,
      errorMaxLines: 3,
      suffixIcon: suffix,
    ),
  );
}

/// A destination in [AppBottomNav].
class AppNavDestination {
  const new({
    required this.icon,
    required this.label,
    this.id,
    this.isAdd = false,
  });

  final IconData icon;
  final String label;

  /// A stable name for tests and tools: the destination gets `Key('nav.<id>')`
  /// and the semantics identifier `nav.<id>`, which `tool/memory_check.ps1`
  /// reads from the screen (Android's resource-id).
  final String? id;

  /// The centre Add button: emphasised, and opens a screen instead of a tab.
  final bool isAdd;
}

/// The bottom navigation with a centre Add (PLAN §11.1, §12.4). Each label
/// stays on one line and is never cut: one too wide for its slot (English
/// "Transactions" at 360 dp) is drawn just small enough to fit
/// ([_OneLineLabel]).
class AppBottomNav extends StatelessWidget {
  const new({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<AppNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return NavigationBar(
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      destinations: [
        for (final destination in destinations)
          _OneLineLabel(
            label: destination.label,
            child: _identified(
              destination.id,
              NavigationDestination(
                key: destination.id == null
                    ? null
                    : Key('nav.${destination.id}'),
                icon: destination.isAdd
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: AppRadius.card,
                        ),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.xs,
                          ),
                          child: Icon(
                            destination.icon,
                            color: colors.onPrimary,
                          ),
                        ),
                      )
                    : Icon(destination.icon),
                label: destination.label,
              ),
            ),
          ),
      ],
    );
  }
}

/// [child] in its own semantics node named `nav.<id>`, when there's an [id].
Widget _identified(String? id, Widget child) => id == null
    ? child
    : Semantics(container: true, identifier: 'nav.$id', child: child);

/// Keeps a [NavigationDestination]'s label on one line, uncut. Material's
/// label is a plain `String` that wraps when it's wider than its slot, and
/// its text scaling stops at 1.3. When the label wouldn't fit, this lowers
/// the text scale of this destination only, just enough for it to fit;
/// every other label keeps its size. [NavigationBar] finds its destination
/// through an inherited widget, so the wrapper changes nothing else.
class _OneLineLabel extends StatelessWidget {
  const new({required this.label, required this.child});

  final String label;
  final Widget child;

  /// Material's own cap on the labels' text scale (`NavigationBar`).
  static const _materialMaxScale = 1.3;

  /// A little room for rounding: the width of text isn't quite linear in
  /// its scale.
  static const _slack = 0.98;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final media = MediaQuery.of(context);
      final direction = Directionality.of(context);
      final theme = NavigationBarTheme.of(context);
      final style = DefaultTextStyle.of(context).style
          .merge(theme.labelTextStyle?.resolve(const {WidgetState.selected}));
      final scaler = media.textScaler.clamp(maxScaleFactor: _materialMaxScale);
      final available =
          constraints.maxWidth -
          (theme.labelPadding?.resolve(direction).horizontal ?? 0);
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      final needed = painter.width;
      painter.dispose();
      if (needed <= available) {
        return child;
      }
      final fontSize = style.fontSize ?? 14;
      final fitted = scaler.scale(fontSize) * available / needed * _slack;
      return MediaQuery(
        data: media.copyWith(textScaler: TextScaler.linear(fitted / fontSize)),
        child: child,
      );
    },
  );
}
