import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/application/account_actions.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for the password right before a sensitive action (2C plan §2,
/// ADR-0028), then runs [call] once with the re-auth token.
///
/// - Returns the step that ends the sheet: [ReauthDone], a [ReauthFailed]
///   from the call (other than "confirm again"), or [ReauthSignedOut]; null
///   when the user closes it.
/// - A wrong password says only that it's wrong: no count of tries left. The
///   fifth ends the session (`auth_session_revoked`), and the sheet closes.
/// - When the call answers `auth_reauth_required`, the sheet stays open for
///   one new re-auth: the old token is never sent again.
/// - An account with Google sign-in can confirm with Google instead, for
///   every purpose but linking Google (the server takes only the password
///   there); an account without a password confirms only with Google. A
///   Google account other than the linked one says so, and doesn't count
///   toward the five wrong passwords. In a build without Google sign-in, a
///   Google-only account is told it isn't available.
Future<ReauthStep<T>?> showReauthSheet<T>(
  BuildContext context, {
  required ReauthPurpose purpose,
  required Future<T> Function(String reauthToken) call,
}) => showModalBottomSheet<ReauthStep<T>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  // Over the whole app, the tab bar too: nothing else can be opened while it
  // asks.
  useRootNavigator: true,
  builder: (context) => ReauthSheet<T>(purpose: purpose, call: call),
);

class ReauthSheet<T> extends ConsumerStatefulWidget {
  const new({required this.purpose, required this.call, super.key});

  final ReauthPurpose purpose;
  final Future<T> Function(String reauthToken) call;

  @override
  ConsumerState<ReauthSheet<T>> createState() => _ReauthSheetState<T>();
}

class _ReauthSheetState<T> extends ConsumerState<ReauthSheet<T>>
    with SubmitState<ReauthSheet<T>> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password
      ..clear()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final styles = AppTextStyles.of(context);
    final profile = ref.watch(accountProfileProvider);
    final hasGoogle =
        profile?.providers.any((m) => m.provider == 'google') ?? false;
    // Linking Google takes only the password (the server's rule).
    final usePassword =
        (profile?.hasPassword ?? false) ||
        widget.purpose == ReauthPurpose.linkGoogle;
    final offerGoogle =
        hasGoogle &&
        widget.purpose != ReauthPurpose.linkGoogle &&
        ref.watch(googleIdTokensProvider).available;
    final failureBanner = failure == null
        ? null
        : NoticeBanner(
            key: const Key('reauth.failure'),
            tone: NoticeTone.error,
            message: failure!,
          );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: AppSpacing.gutter,
        end: AppSpacing.gutter,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.gutter,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.reauthTitle, style: styles.title),
            const SizedBox(height: AppSpacing.sm),
            if (usePassword) ...[
              Text(l10n.reauthBody, style: styles.body),
              const SizedBox(height: AppSpacing.lg),
              PasswordField(
                key: const Key('reauth.password'),
                label: l10n.fieldPassword,
                controller: _password,
                error: fieldFailures['password'],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_confirm()),
              ),
              if (failureBanner != null) ...[
                const SizedBox(height: AppSpacing.md),
                failureBanner,
              ],
              const SizedBox(height: AppSpacing.lg),
              ProgressButton(
                key: const Key('reauth.confirm'),
                label: l10n.actionConfirm,
                busy: busy,
                waitSeconds: waitSeconds,
                onPressed: () => unawaited(_confirm()),
              ),
            ] else if (offerGoogle) ...[
              Text(l10n.reauthGoogleBody, style: styles.body),
              if (failureBanner != null) ...[
                const SizedBox(height: AppSpacing.md),
                failureBanner,
              ],
            ] else
              NoticeBanner(
                key: const Key('reauth.googleUnavailable'),
                tone: NoticeTone.warning,
                message: l10n.errorAuthProviderUnavailable,
              ),
            if (offerGoogle) ...[
              const SizedBox(height: AppSpacing.sm),
              ProgressButton(
                key: const Key('reauth.google'),
                label: l10n.actionConfirmWithGoogle,
                outlined: usePassword,
                busy: busy,
                waitSeconds: waitSeconds,
                onPressed: () => unawaited(_confirmWithGoogle()),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              key: const Key('reauth.cancel'),
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: Text(l10n.actionCancel),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirm() async {
    if (busy) {
      return;
    }
    final l10n = context.l10n;
    final password = _password.text;
    if (password.isEmpty) {
      setState(() {
        failure = null;
        fieldFailures = {'password': l10n.errorFieldRequired};
      });
      return;
    }
    setState(() {
      busy = true;
      failure = null;
      fieldFailures = const {};
    });
    final step = await ref
        .read(accountActionsProvider)
        .withPassword(widget.purpose, password, widget.call);
    _finish(step);
  }

  /// Google's chooser, then the re-auth with its ID token (held only here).
  /// Closing the chooser keeps the sheet open with nothing sent.
  Future<void> _confirmWithGoogle() async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      failure = null;
      fieldFailures = const {};
    });
    final String? idToken;
    try {
      idToken = await ref.read(googleIdTokensProvider).pick();
    } on ApiProblem catch (problem) {
      if (mounted) {
        setState(() => busy = false);
        showProblem(problem);
      }
      return;
    }
    if (!mounted) {
      return;
    }
    if (idToken == null) {
      setState(() => busy = false);
      return;
    }
    final step = await ref
        .read(accountActionsProvider)
        .withGoogle(widget.purpose, idToken, widget.call);
    _finish(step);
  }

  void _finish(ReauthStep<T> step) {
    // Closed while it ran, with the screen under it (AccountGate): another pop
    // would close that screen's own page.
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    final l10n = context.l10n;
    setState(() => busy = false);
    switch (step) {
      case ReauthFailed(wrongPassword: true):
        _password.clear();
        setState(() => fieldFailures = {'password': l10n.reauthWrongPassword});
      case ReauthFailed(wrongGoogleAccount: true):
        setState(() => failure = l10n.reauthWrongGoogleAccount);
      case ReauthFailed(confirmAgain: true, :final problem):
        _password.clear();
        showProblem(problem);
      case ReauthFailed(fromAction: false, :final problem):
        showProblem(problem);
      case ReauthDone() || ReauthFailed() || ReauthSignedOut():
        _password.clear();
        Navigator.of(context).pop(step);
    }
  }
}
