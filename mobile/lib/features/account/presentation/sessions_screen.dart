import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/api/problem_text.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:material_ui/material_ui.dart';

/// The account's sessions (`GET /v1/sessions`): each device's name (in its
/// own direction, since the user or the phone chose it), platform, app
/// version and when it was last active, with "This device" marked. Another
/// device can be signed out, or all of them at once; this device signs out
/// with Sign out instead (2C plan §2).
class SessionsScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  List<SessionDto>? _sessions;
  ApiProblem? _problem;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!mounted) {
      return; // The session ended meanwhile, and the screen closed.
    }
    setState(() => _problem = null);
    try {
      final sessions = await ref.read(authApiProvider).sessions();
      sessions.sort((a, b) {
        if (a.current != b.current) {
          return a.current ? -1 : 1;
        }
        return b.lastSeenAt.compareTo(a.lastSeenAt);
      });
      if (mounted) {
        setState(() => _sessions = sessions);
      }
    } on ApiProblem catch (problem) {
      if (mounted) {
        setState(() => _problem = problem);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sessions = _sessions;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sessionsTitle)),
      body: switch ((sessions, _problem)) {
        (_, final ApiProblem problem) => ErrorState(
          message: problemText(l10n, problem),
          onRetry: () => unawaited(_load()),
        ),
        (null, _) => const Skeleton(),
        (final List<SessionDto> list, _) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            children: [
              for (final session in list) _row(l10n, session),
              if (list.any((session) => !session.current))
                Padding(
                  padding: const EdgeInsetsDirectional.all(AppSpacing.gutter),
                  child: OutlinedButton(
                    key: const Key('sessions.signOutOthers'),
                    onPressed: _busy ? null : () => unawaited(_revokeOthers()),
                    child: Text(l10n.actionSignOutOthers),
                  ),
                ),
            ],
          ),
        ),
      },
    );
  }

  Widget _row(AppLocalizations l10n, SessionDto session) {
    final colors = AppColors.of(context);
    final name = firstStrongIsolate(session.deviceName);
    return ListTile(
      key: Key('sessions.${session.id}'),
      minTileHeight: AppSpacing.rowHeight,
      leading: Icon(LucideIcons.smartphone, color: colors.onSurfaceVariant),
      title: Text(name),
      subtitle: Text(
        [
          if (session.current) l10n.sessionThisDevice,
          l10n.sessionDetails(
            _platformName(session.platform),
            session.appVersion,
            _when(session.lastSeenAt),
          ),
        ].join('\n'),
      ),
      isThreeLine: session.current,
      trailing: session.current
          ? null
          : IconButton(
              key: Key('sessions.${session.id}.signOut'),
              tooltip: l10n.sessionSignOutDevice(name),
              icon: const Icon(LucideIcons.log_out),
              onPressed: _busy ? null : () => unawaited(_revoke(session)),
            ),
    );
  }

  String _when(DateTime at) {
    final local = at.toLocal();
    final material = MaterialLocalizations.of(context);
    return '${material.formatMediumDate(local)}, '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  static String _platformName(String platform) => switch (platform) {
    'android' => 'Android',
    'ios' => 'iOS',
    _ => platform,
  };

  Future<void> _revoke(SessionDto session) async {
    final l10n = context.l10n;
    final name = firstStrongIsolate(session.deviceName);
    if (!await _confirm(l10n.sessionSignOutDeviceTitle(name))) {
      return;
    }
    await _change(() => ref.read(authApiProvider).revokeSession(session.id));
  }

  Future<void> _revokeOthers() async {
    if (!await _confirm(context.l10n.signOutOthersTitle)) {
      return;
    }
    await _change(() => ref.read(authApiProvider).revokeOtherSessions());
  }

  Future<bool> _confirm(String title) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(l10n.signOutDeviceBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            key: const Key('sessions.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.actionSignOut),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _change(Future<void> Function() call) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await call();
      messenger.showSnackBar(SnackBar(content: Text(l10n.signedOut)));
    } on ApiProblem catch (problem) {
      messenger.showSnackBar(
        SnackBar(content: Text(problemText(l10n, problem))),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    await _load();
  }
}
