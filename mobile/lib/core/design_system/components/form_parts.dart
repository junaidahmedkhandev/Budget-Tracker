import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// A password field with a show/hide button (PLAN §12.4). The keyboard
/// neither suggests nor learns what is typed, and nothing is trimmed: the
/// text is sent as typed (PLAN §10.2).
class PasswordField extends StatefulWidget {
  const new({
    required this.label,
    required this.controller,
    this.helper,
    this.error,
    this.newPassword = false,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.enabled = true,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? helper;
  final String? error;

  /// A password being chosen, not typed from memory: password managers offer
  /// to save it instead of filling it.
  final bool newPassword;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final bool enabled;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  var _shown = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = _shown ? l10n.actionHidePassword : l10n.actionShowPassword;
    return AppTextField(
      label: widget.label,
      controller: widget.controller,
      helper: widget.helper,
      error: widget.error,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      textInputAction: widget.textInputAction,
      enabled: widget.enabled,
      keyboardType: TextInputType.visiblePassword,
      autofillHints: [
        if (widget.newPassword)
          AutofillHints.newPassword
        else
          AutofillHints.password,
      ],
      obscureText: !_shown,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      suffix: IconButton(
        tooltip: label,
        icon: Icon(_shown ? LucideIcons.eye_off : LucideIcons.eye),
        onPressed: () => setState(() => _shown = !_shown),
      ),
    );
  }
}

/// How a [NoticeBanner] reads: shown by its icon and words, never color
/// alone (PLAN §12.4).
enum NoticeTone { info, warning, error }

/// A notice at the top of a screen or form, with optional actions: an
/// address to confirm, a session that ended, a failed request. With
/// [onDismiss] it has a close button at its end (a remote notice the user
/// may hide).
class NoticeBanner extends StatelessWidget {
  const new({
    required this.message,
    this.title,
    this.tone = NoticeTone.info,
    this.actions = const [],
    this.onDismiss,
    super.key,
  });

  final String? title;
  final String message;
  final NoticeTone tone;

  /// Buttons under the text, usually [TextButton]s.
  final List<Widget> actions;

  /// Hides the notice; null for one that stays.
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final styles = AppTextStyles.of(context);
    final (icon, color) = switch (tone) {
      NoticeTone.info => (LucideIcons.info, colors.primary),
      NoticeTone.warning => (
        LucideIcons.triangle_exclamation_point,
        colors.warning,
      ),
      NoticeTone.error => (LucideIcons.circle_exclamation_point, colors.error),
    };
    return Semantics(
      container: true,
      liveRegion: tone == NoticeTone.error,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          borderRadius: AppRadius.card,
          border: BorderDirectional(
            start: BorderSide(color: color, width: AppSpacing.xs),
          ),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null) ...[
                      Text(title!, style: styles.titleSmall),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                    Text(message, style: styles.body),
                    if (actions.isNotEmpty)
                      Wrap(spacing: AppSpacing.sm, children: actions)
                    else
                      const SizedBox(height: AppSpacing.xs),
                  ],
                ),
              ),
              if (onDismiss != null)
                IconButton(
                  key: const Key('noticeBanner.dismiss'),
                  onPressed: onDismiss,
                  tooltip: context.l10n.actionDismiss,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.x),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A form's main button. While [busy] it shows progress and can't be
/// pressed again; with [waitSeconds] it counts down a 429's `Retry-After`
/// instead of its label, in seconds under a minute and in whole minutes,
/// rounded up, from there. A [destructive] one (deleting the account) is in the
/// theme's error colors, and its label says what it does (PLAN §12.4). An
/// [outlined] one is a form's other way on (Continue with Google).
class ProgressButton extends StatelessWidget {
  const new({
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.waitSeconds,
    this.destructive = false,
    this.outlined = false,
    super.key,
  }) : assert(
         !(destructive && outlined),
         'A destructive action is a filled button.',
       );

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final int? waitSeconds;
  final bool destructive;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final waiting = waitSeconds != null && waitSeconds! > 0;
    final text = waiting ? _waitText(context.l10n, waitSeconds!) : label;
    final scheme = Theme.of(context).colorScheme;
    final pressed = busy || waiting ? null : onPressed;
    final child = busy
        ? Semantics(
            label: label,
            child: const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        : Text(text, textAlign: TextAlign.center);
    if (outlined) {
      return OutlinedButton(onPressed: pressed, child: child);
    }
    return FilledButton(
      style: destructive
          ? FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            )
          : null,
      onPressed: pressed,
      child: child,
    );
  }

  static String _waitText(AppLocalizations l10n, int seconds) => seconds < 60
      ? l10n.actionRetryIn(seconds)
      : l10n.actionRetryInMinutes((seconds + 59) ~/ 60);
}
