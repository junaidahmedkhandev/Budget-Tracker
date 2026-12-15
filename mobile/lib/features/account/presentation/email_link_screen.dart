import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:kitaab/features/account/application/email_link_actions.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// The screen an email link opens, one per [EmailLinkPage] (2C plan §2.1).
///
/// The link reaches it in memory ([PendingEmailLink]), never through the
/// route, and stays only in this screen's state: nothing restores it, and it
/// is dropped when the screen closes. Verify and confirm run at once (the
/// tap on the link is the user's request); reset and restore need a new
/// password; revert asks first, because it removes the password and Google
/// sign-in.
class EmailLinkScreen extends ConsumerStatefulWidget {
  const new({required this.page, super.key});

  final EmailLinkPage page;

  @override
  ConsumerState<EmailLinkScreen> createState() => _EmailLinkScreenState();
}

class _EmailLinkScreenState extends ConsumerState<EmailLinkScreen>
    with SubmitState<EmailLinkScreen> {
  EmailLink? _link;
  var _done = false;
  final _password = TextEditingController();

  static const _tokenInvalid = 'token_invalid';
  static const _verifyRequiresSignIn = 'verify_requires_sign_in';

  EmailLinkPage get _page => widget.page;

  bool get _runsAtOnce =>
      _page == EmailLinkPage.verifyEmail || _page == EmailLinkPage.confirmEmail;

  bool get _needsPassword =>
      _page == EmailLinkPage.resetPassword ||
      _page == EmailLinkPage.restoreAccount;

  @override
  void initState() {
    super.initState();
    _link = ref.read(pendingEmailLinkProvider).take(_page);
    if (_link != null && _runsAtOnce) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
    }
    if (_needsPassword) {
      _password.addListener(_passwordChanged);
    }
  }

  void _passwordChanged() => setState(() {});

  @override
  void dispose() {
    _link = null;
    _password
      ..removeListener(_passwordChanged)
      ..clear()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authStatusProvider, _retryOnceSignedIn);
    final l10n = context.l10n;
    return FormPage(
      title: _title(l10n),
      children: [
        if (_link == null && !_done) ..._incomplete(l10n),
        if (_done) ..._finished(l10n),
        if (_link != null && !_done) ..._form(l10n),
      ],
    );
  }

  List<Widget> _incomplete(AppLocalizations l10n) => [
    FormText(l10n.linkIncomplete),
    OutlinedButton(
      key: const Key('emailLink.paste'),
      onPressed: () => context.pushReplacement(Routes.pasteLink),
      child: Text(l10n.actionPasteLink),
    ),
  ];

  List<Widget> _finished(AppLocalizations l10n) {
    final signInNext =
        _page == EmailLinkPage.resetPassword ||
        _page == EmailLinkPage.restoreAccount;
    return [
      NoticeBanner(
        key: const Key('emailLink.done'),
        message: switch (_page) {
          EmailLinkPage.verifyEmail => l10n.linkVerifyDone,
          EmailLinkPage.resetPassword => l10n.linkResetDone,
          EmailLinkPage.confirmEmail => l10n.linkConfirmEmailDone,
          EmailLinkPage.revertEmail => l10n.linkRevertDone,
          EmailLinkPage.restoreAccount => l10n.linkRestoreDone,
        },
      ),
      if (signInNext)
        FilledButton(
          key: const Key('emailLink.signIn'),
          onPressed: () => context.pushReplacement(Routes.signIn),
          child: Text(l10n.actionSignIn),
        )
      else
        FilledButton(
          key: const Key('emailLink.continue'),
          onPressed: () => context.go(Routes.home),
          child: Text(l10n.actionContinue),
        ),
    ];
  }

  List<Widget> _form(AppLocalizations l10n) {
    final tokenCode = problem?.fieldCode('token');
    return [
      if (_intro(l10n) case final intro?) FormText(intro),
      if (_needsPassword)
        PasswordField(
          key: const Key('emailLink.password'),
          label: l10n.fieldNewPassword,
          controller: _password,
          newPassword: true,
          helper: newPasswordHelper(l10n, _password.text),
          error: fieldFailures['newPassword'],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_run()),
        ),
      if (busy && _runsAtOnce) ...[
        FormText(l10n.linkWorking),
        const LinearProgressIndicator(),
      ],
      if (failure != null)
        NoticeBanner(
          key: const Key('emailLink.failure'),
          tone: NoticeTone.error,
          message: failure!,
        ),
      if (!_runsAtOnce || (failure != null && tokenCode != _tokenInvalid))
        ProgressButton(
          key: const Key('emailLink.submit'),
          label: switch (_page) {
            EmailLinkPage.resetPassword ||
            EmailLinkPage.restoreAccount => l10n.actionSavePassword,
            EmailLinkPage.revertEmail => l10n.actionKeepOldEmail,
            _ => l10n.actionRetry,
          },
          busy: busy,
          waitSeconds: waitSeconds,
          onPressed: () => unawaited(_run()),
        ),
      if (tokenCode == _verifyRequiresSignIn)
        OutlinedButton(
          key: const Key('emailLink.signInFirst'),
          onPressed: () => unawaited(context.push(Routes.signIn)),
          child: Text(l10n.actionSignIn),
        ),
      if (tokenCode == _verifyRequiresSignIn ||
          (tokenCode == _tokenInvalid && _page == EmailLinkPage.resetPassword))
        TextButton(
          key: const Key('emailLink.forgot'),
          onPressed: () => context.pushReplacement(Routes.forgotPassword),
          child: Text(l10n.actionForgotPassword),
        ),
    ];
  }

  String _title(AppLocalizations l10n) => switch (_page) {
    EmailLinkPage.verifyEmail => l10n.linkVerifyTitle,
    EmailLinkPage.resetPassword => l10n.linkResetTitle,
    EmailLinkPage.confirmEmail => l10n.linkConfirmEmailTitle,
    EmailLinkPage.revertEmail => l10n.linkRevertTitle,
    EmailLinkPage.restoreAccount => l10n.linkRestoreTitle,
  };

  String? _intro(AppLocalizations l10n) => switch (_page) {
    EmailLinkPage.resetPassword => l10n.linkResetBody,
    EmailLinkPage.revertEmail => l10n.linkRevertBody,
    EmailLinkPage.restoreAccount => l10n.linkRestoreBody,
    _ => null,
  };

  Future<void> _run() async {
    final link = _link;
    if (link == null || busy) {
      return;
    }
    final l10n = context.l10n;
    final password = _password.text;
    if (_needsPassword) {
      final local = newPasswordProblem(l10n, password);
      if (local != null) {
        setState(() {
          failure = null;
          fieldFailures = {'newPassword': local};
        });
        return;
      }
    }
    final actions = ref.read(emailLinkActionsProvider);
    final ok = await submit(
      () => switch (_page) {
        EmailLinkPage.verifyEmail => actions.verifyEmail(link),
        EmailLinkPage.resetPassword => actions.resetPassword(link, password),
        EmailLinkPage.confirmEmail => actions.confirmEmail(link),
        EmailLinkPage.revertEmail => actions.revertEmail(link),
        EmailLinkPage.restoreAccount => actions.restoreAccount(link, password),
      },
      fields: const {'newPassword'},
    );
    if (ok && mounted) {
      setState(() {
        _done = true;
        _link = null;
      });
      _password.clear();
    }
  }

  /// `verify_requires_sign_in`: the link stays usable, so when a sign-in
  /// comes back to this screen, however it was done (closeSignInChain), the
  /// link is tried again, signed in.
  void _retryOnceSignedIn(AuthState? _, AuthState next) {
    if (next is SignedIn &&
        problem?.fieldCode('token') == _verifyRequiresSignIn) {
      unawaited(_run());
    }
  }
}
