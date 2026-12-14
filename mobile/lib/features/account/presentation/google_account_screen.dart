import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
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

/// Settings › Account › Google (2C plan §2): add Google sign-in, or remove it.
///
/// - **Add** (`POST /v1/me/google`): the Google account is chosen first, then
///   the password confirms it (`link_google` takes only the password). It
///   needs a confirmed address, as the server does.
/// - **Remove** (`DELETE /v1/me/google`): after a re-auth (password or
///   Google), while a password remains; every other device is signed out.
///
/// The ID token lives in one local variable for the one call that sends it.
class GoogleAccountScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<GoogleAccountScreen> createState() =>
      _GoogleAccountScreenState();
}

class _GoogleAccountScreenState extends ConsumerState<GoogleAccountScreen>
    with SubmitState<GoogleAccountScreen> {
  /// What the last action did, shown above the current state.
  String? _done;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profile = ref.watch(accountProfileProvider);
    return AccountGate(
      title: l10n.googleTitle,
      child: FormPage(
        title: l10n.googleTitle,
        children: [
          if (_done != null)
            NoticeBanner(key: const Key('google.done'), message: _done!),
          ...switch (profile) {
            null => const <Widget>[],
            _ when _googleOf(profile) != null => _linked(
              l10n,
              profile,
              _googleOf(profile)!,
            ),
            MeDto(emailVerified: false) => [
              VerifyEmailBanner(profile: profile),
            ],
            _ => _notLinked(l10n),
          },
        ],
      ),
    );
  }

  List<Widget> _linked(
    AppLocalizations l10n,
    MeDto profile,
    SignInMethodDto google,
  ) {
    final name = firstStrongIsolate(google.displayName ?? l10n.accountGoogle);
    return [
      FormText(l10n.googleLinkedBody(name)),
      if (!google.inboxProven)
        NoticeBanner(
          key: const Key('google.unproven'),
          tone: NoticeTone.warning,
          message: l10n.accountGoogleUnproven(name),
        ),
      if (profile.hasPassword) ...[
        FormText(l10n.googleRemoveBody),
        ?_failureBanner(),
        ProgressButton(
          key: const Key('google.remove'),
          label: l10n.actionRemoveGoogle,
          destructive: true,
          busy: busy,
          waitSeconds: waitSeconds,
          onPressed: () => unawaited(_remove()),
        ),
      ] else ...[
        NoticeBanner(
          key: const Key('google.needsPassword'),
          tone: NoticeTone.warning,
          message: l10n.googleRemoveNeedsPassword,
        ),
        OutlinedButton(
          key: const Key('google.addPassword'),
          onPressed: () => unawaited(context.push(Routes.changePassword)),
          child: Text(l10n.accountAddPassword),
        ),
      ],
    ];
  }

  List<Widget> _notLinked(AppLocalizations l10n) => [
    FormText(l10n.googleAddBody),
    if (!ref.watch(googleIdTokensProvider).available)
      NoticeBanner(
        key: const Key('google.unavailable'),
        tone: NoticeTone.warning,
        message: l10n.errorAuthProviderUnavailable,
      )
    else ...[
      ?_failureBanner(),
      ProgressButton(
        key: const Key('google.add'),
        label: l10n.actionAddGoogle,
        busy: busy,
        waitSeconds: waitSeconds,
        onPressed: () => unawaited(_add()),
      ),
    ],
  ];

  Widget? _failureBanner() => failure == null
      ? null
      : NoticeBanner(
          key: const Key('google.failure'),
          tone: NoticeTone.error,
          message: failure!,
        );

  Future<void> _add() async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      failure = null;
      _done = null;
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
    setState(() => busy = false);
    if (idToken == null) {
      return; // The chooser was closed.
    }
    final actions = ref.read(accountActionsProvider);
    final step = await showReauthSheet<void>(
      context,
      purpose: ReauthPurpose.linkGoogle,
      call: (reauthToken) => actions.linkGoogle(idToken!, reauthToken),
    );
    if (!mounted) {
      return;
    }
    final l10n = context.l10n;
    switch (step) {
      case ReauthDone():
        setState(() => _done = l10n.googleAdded);
      case ReauthFailed(:final problem) when problem.code == _providerConflict:
        // Adding has its own text: the Google account is someone's sign-in
        // already (the caller holds it), or this account has Google.
        showProblem(problem);
        setState(() => failure = l10n.errorGoogleLinkConflict);
      case ReauthFailed(:final problem):
        showProblem(problem);
        if (problem.code == _emailNotVerified) {
          unawaited(refreshProfileQuietly(ref));
        }
      case ReauthSignedOut() || null:
        break;
    }
  }

  Future<void> _remove() async {
    if (busy) {
      return;
    }
    setState(() {
      failure = null;
      _done = null;
    });
    final actions = ref.read(accountActionsProvider);
    final step = await showReauthSheet<void>(
      context,
      purpose: ReauthPurpose.unlinkGoogle,
      call: actions.unlinkGoogle,
    );
    if (!mounted) {
      return;
    }
    switch (step) {
      case ReauthDone():
        setState(() => _done = context.l10n.googleRemoved);
      case ReauthFailed(:final problem):
        showProblem(problem);
      case ReauthSignedOut() || null:
        break;
    }
  }

  static const _providerConflict = 'auth_provider_conflict';
  static const _emailNotVerified = 'auth_email_not_verified';
}

/// The account's Google sign-in, if it has one (one per account).
SignInMethodDto? _googleOf(MeDto profile) {
  for (final method in profile.providers) {
    if (method.provider == 'google') {
      return method;
    }
  }
  return null;
}
