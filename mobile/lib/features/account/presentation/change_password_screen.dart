import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/account_actions.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/account/presentation/account_gate.dart';
import 'package:kitaab/features/account/presentation/account_notice.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/reauth_sheet.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// Settings › Account › Change password, or Add a password for an account
/// without one (2C plan §2). Both are `POST /v1/me/password` after a re-auth:
/// every other device is signed out, and the Google sign-ins that aren't
/// inbox-proven are removed. The screen warns about those first (B1's
/// `inboxProven`), and names what went afterwards.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen>
    with SubmitState<ChangePasswordScreen> {
  final _password = TextEditingController();

  /// Set after a success: what the server removed, and whether it was an add.
  ({bool added, List<SignInMethodDto> removed})? _done;

  @override
  void initState() {
    super.initState();
    _password.addListener(_passwordChanged);
  }

  void _passwordChanged() => setState(() {});

  @override
  void dispose() {
    _password
      ..removeListener(_passwordChanged)
      ..clear()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profile = ref.watch(accountProfileProvider);
    final adding = _done?.added ?? !(profile?.hasPassword ?? true);
    final title = adding ? l10n.accountAddPassword : l10n.accountChangePassword;
    return AccountGate(
      title: title,
      child: FormPage(
        title: title,
        children: switch (profile) {
          _ when _done != null => _finished(l10n, _done!),
          null => const [],
          MeDto(emailVerified: false) => [VerifyEmailBanner(profile: profile)],
          _ => _form(l10n, profile, adding: adding),
        },
      ),
    );
  }

  List<Widget> _form(
    AppLocalizations l10n,
    MeDto profile, {
    required bool adding,
  }) => [
    FormText(adding ? l10n.addPasswordBody : l10n.changePasswordBody),
    for (final google in unprovenGoogle(profile))
      NoticeBanner(
        key: const Key('changePassword.googleWarning'),
        tone: NoticeTone.warning,
        message: l10n.changePasswordGoogleWarning(
          firstStrongIsolate(google.displayName ?? l10n.accountGoogle),
        ),
      ),
    PasswordField(
      key: const Key('changePassword.password'),
      label: l10n.fieldNewPassword,
      controller: _password,
      newPassword: true,
      helper: newPasswordHelper(l10n, _password.text),
      error: fieldFailures['newPassword'],
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => unawaited(_submit(adding: adding)),
    ),
    if (failure != null)
      NoticeBanner(
        key: const Key('changePassword.failure'),
        tone: NoticeTone.error,
        message: failure!,
      ),
    ProgressButton(
      key: const Key('changePassword.submit'),
      label: l10n.actionSavePassword,
      busy: busy,
      waitSeconds: waitSeconds,
      onPressed: () => unawaited(_submit(adding: adding)),
    ),
  ];

  List<Widget> _finished(
    AppLocalizations l10n,
    ({bool added, List<SignInMethodDto> removed}) done,
  ) => [
    NoticeBanner(
      key: const Key('changePassword.done'),
      message: done.added ? l10n.passwordAddedDone : l10n.passwordChangedDone,
    ),
    for (final method in done.removed)
      NoticeBanner(
        key: const Key('changePassword.removed'),
        tone: NoticeTone.warning,
        message: l10n.passwordGoogleRemoved(
          firstStrongIsolate(method.displayName ?? l10n.accountGoogle),
        ),
      ),
    FilledButton(
      key: const Key('changePassword.close'),
      onPressed: () => context.pop(),
      child: Text(l10n.actionDone),
    ),
  ];

  Future<void> _submit({required bool adding}) async {
    if (busy) {
      return;
    }
    final l10n = context.l10n;
    final password = _password.text;
    final local = newPasswordProblem(l10n, password);
    if (local != null) {
      setState(() {
        failure = null;
        fieldFailures = {'newPassword': local};
      });
      return;
    }
    setState(() {
      failure = null;
      fieldFailures = const {};
    });
    final actions = ref.read(accountActionsProvider);
    final step = await showReauthSheet<ChangePasswordResult>(
      context,
      purpose: ReauthPurpose.changePassword,
      call: (reauthToken) => actions.changePassword(password, reauthToken),
    );
    if (!mounted) {
      return;
    }
    switch (step) {
      case ReauthDone(:final value):
        _password.clear();
        setState(
          () => _done = (added: adding, removed: value.removedSignInMethods),
        );
      case ReauthFailed(:final problem):
        showProblem(problem, fields: const {'newPassword'});
        if (problem.code == 'auth_email_not_verified') {
          unawaited(refreshProfileQuietly(ref));
        }
      case ReauthSignedOut() || null:
        break;
    }
  }
}

/// The account's Google sign-ins that aren't inbox-proven: the next password
/// change or reset removes them (PLAN §10.2).
List<SignInMethodDto> unprovenGoogle(MeDto profile) => [
  for (final method in profile.providers)
    if (method.provider == 'google' && !method.inboxProven) method,
];
