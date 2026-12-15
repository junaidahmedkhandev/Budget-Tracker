import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:material_ui/material_ui.dart';

/// A screen under Settings › Account: it's open only as long as the session
/// it was opened in. When that session ends, for any reason, or another one
/// replaces it, the screen closes, with any sheet or dialog over it, and
/// Account shows what happened.
///
/// A screen that isn't in front then (another tab is open, or a link's
/// screen is over it) drops its content at once, with whatever was typed in
/// it, and closes when it comes to the front, before it can be used.
class AccountGate extends ConsumerStatefulWidget {
  const new({required this.location, required this.child, super.key});

  /// The screen's own route, one of [locations].
  final String location;
  final Widget child;

  static const Set<String> locations = {
    Routes.sessions,
    Routes.changePassword,
    Routes.changeEmail,
    Routes.googleAccount,
    Routes.deleteAccount,
  };

  @override
  ConsumerState<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends ConsumerState<AccountGate> {
  late final GoRouter _router;

  /// The session itself, not the provider: a provider's listeners pause
  /// while the screen isn't in front.
  late final StreamSubscription<AuthState> _session;
  var _open = true;

  @override
  void initState() {
    super.initState();
    _router = GoRouter.of(context);
    final session = ref.read(authSessionProvider);
    _session = session.changes.listen((_) => _end());
    if (session.state is! SignedIn) {
      _open = false;
      _closeSoon();
    }
    _router.routerDelegate.addListener(_closeSoon);
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_closeSoon);
    unawaited(_session.cancel());
    super.dispose();
  }

  bool get _inFront =>
      _router.routerDelegate.currentConfiguration.last.matchedLocation ==
      widget.location;

  void _end() {
    if (!_open) {
      return;
    }
    if (_inFront) {
      _open = false;
      _close();
    } else {
      setState(() => _open = false);
    }
  }

  /// After the frame: the router may be in the middle of a change.
  void _closeSoon() {
    if (_open) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _close();
      }
    });
  }

  /// Closes what is over the screen (the re-auth sheet, a dialog), then the
  /// screen.
  void _close() {
    while (_inFront && _router.canPop()) {
      _router.pop();
    }
  }

  @override
  Widget build(BuildContext context) =>
      _open ? widget.child : const Scaffold(body: SizedBox.shrink());
}

/// Fetches the account again, for a screen that learned it changed (an
/// address the server says isn't confirmed); a failure keeps the cached one.
Future<void> refreshProfileQuietly(WidgetRef ref) async {
  try {
    await ref.read(accountProfileProvider.notifier).refresh();
  } on ApiProblem {
    // The cached profile stays; the account screen asks again.
  }
}
