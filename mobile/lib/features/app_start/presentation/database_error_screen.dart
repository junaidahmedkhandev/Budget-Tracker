import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/design_system/components/centered_scroll_view.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/set_aside_data_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Runs instead of the app when it can't start, most often because its data
/// can't be opened (ADR-0002, owner, Phase 1). It needs nothing from the
/// database, so it follows the phone's language.
class DatabaseErrorApp extends StatelessWidget {
  const new({
    required this.failure,
    required this.onRetry,
    required this.onStartFresh,
    required this.onSignInToRestore,
    required this.setAside,
    super.key,
  });

  final StartupFailure failure;
  final Future<StartupFailure?> Function() onRetry;
  final Future<StartupFailure?> Function() onStartFresh;
  final Future<StartupFailure?> Function() onSignInToRestore;
  final SetAsideData setAside;

  @override
  Widget build(BuildContext context) {
    final language = AppLocales.fromDevice(
      WidgetsBinding.instance.platformDispatcher.locale,
    ).languageCode;
    return MaterialApp(
      // No DEBUG ribbon, as in the app (KitaabApp).
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => context.l10n.appName,
      supportedLocales: AppLocales.supported,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: buildAppTheme(
        brightness: Brightness.light,
        languageCode: language,
      ),
      darkTheme: buildAppTheme(
        brightness: Brightness.dark,
        languageCode: language,
      ),
      home: DatabaseErrorScreen(
        failure: failure,
        onRetry: onRetry,
        onStartFresh: onStartFresh,
        onSignInToRestore: onSignInToRestore,
        setAside: setAside,
      ),
    );
  }
}

/// "Your data can't be opened right now", with Try again. Start fresh, which
/// sets the data aside and never deletes it, is offered after as many failed
/// retries as the latest failure calls for, and runs only after a
/// confirmation; it never happens by itself (ADR-0002). A full disk, an
/// unexpected error and a failure outside the database ("The app couldn't
/// start") offer Try again only, with what to do first.
///
/// For every database failure but a full disk, "Set aside and sign in" sets the
/// data aside as start fresh does (after a confirmation), and the app opens on
/// a screen that says so and offers Sign in. Books come back from the account
/// only once sync exists (Phase 3); the texts say so. When data
/// was set aside before, its manager is a tap away: restore or delete (2C).
/// Restore from a backup file comes in Phase 6.
class DatabaseErrorScreen extends StatefulWidget {
  const new({
    required this.failure,
    required this.onRetry,
    required this.onStartFresh,
    required this.onSignInToRestore,
    required this.setAside,
    super.key,
  });

  /// Why the app couldn't start the first time.
  final StartupFailure failure;

  /// Tries again; null when the app started, or why it still couldn't.
  final Future<StartupFailure?> Function() onRetry;

  /// Sets the data aside and starts empty; null when the app started.
  final Future<StartupFailure?> Function() onStartFresh;

  /// Sets the data aside, starts empty and opens "Restore from your
  /// account"; null when the app started.
  final Future<StartupFailure?> Function() onSignInToRestore;

  /// The data set aside before, for its manager.
  final SetAsideData setAside;

  @override
  State<DatabaseErrorScreen> createState() => _DatabaseErrorScreenState();
}

class _DatabaseErrorScreenState extends State<DatabaseErrorScreen> {
  late StartupFailure _failure = widget.failure;
  var _failedRetries = 0;
  var _busy = false;

  /// How many set-aside files there are; 0 until known, or when they can't
  /// be listed (a damaged key record).
  var _setAsideCount = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_countSetAside());
  }

  Future<void> _countSetAside() async {
    int count;
    try {
      count = (await widget.setAside.list()).length;
    } on Object {
      count = 0;
    }
    if (mounted) {
      setState(() => _setAsideCount = count);
    }
  }

  bool get _offerStartFresh => switch (_failure.startFreshAfterFailedRetries) {
    final after? => _failedRetries >= after,
    null => false,
  };

  /// Setting the data aside frees no space, and the new database needs some,
  /// so a full disk doesn't offer it (as start fresh, ADR-0002); nor does a
  /// failure outside the database.
  bool get _offerSignInToRestore => switch (_failure.databaseReason) {
    null || DatabaseUnavailableReason.diskFull => false,
    _ => true,
  };

  Future<void> _retry() async {
    await _run(widget.onRetry, countFailure: true);
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    required String key,
  }) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            key: const Key('databaseError.cancelStartFresh'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            key: Key(key),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _startFresh() async {
    final l10n = context.l10n;
    if (await _confirm(
      title: l10n.databaseStartFreshTitle,
      body: l10n.databaseStartFreshBody,
      action: l10n.databaseStartFreshConfirm,
      key: 'databaseError.confirmStartFresh',
    )) {
      await _run(widget.onStartFresh, countFailure: false);
    }
  }

  Future<void> _signInToRestore() async {
    final l10n = context.l10n;
    if (await _confirm(
      title: l10n.signInToRestoreTitle,
      body: l10n.signInToRestoreBody,
      action: l10n.signInToRestoreConfirm,
      key: 'databaseError.confirmSignInToRestore',
    )) {
      await _run(widget.onSignInToRestore, countFailure: false);
    }
  }

  Future<void> _openSetAside() async {
    final failure = await Navigator.of(context).push<StartupFailure>(
      MaterialPageRoute(
        builder: (context) => SetAsideDataScreen(
          data: widget.setAside,
          onChanged: () => unawaited(_countSetAside()),
        ),
      ),
    );
    await _countSetAside();
    if (failure != null && mounted) {
      // A restore ran, and the app couldn't start on the restored data.
      setState(() => _failure = failure);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.databaseErrorRetryFailed)),
      );
    }
  }

  Future<void> _run(
    Future<StartupFailure?> Function() action, {
    required bool countFailure,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    StartupFailure? failure;
    try {
      failure = await action();
    } on Object {
      // The startup sequence reports and returns its failures; this keeps the
      // screen usable whatever happens.
      failure = _failure;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      if (failure != null) {
        _failure = failure;
        if (countFailure) {
          _failedRetries++;
        }
      }
    });
    if (failure != null) {
      // A failed start fresh may have set the data aside all the same.
      unawaited(_countSetAside());
      final l10n = context.l10n;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            failure.databaseReason == null
                ? l10n.appStartErrorRetryFailed
                : l10n.databaseErrorRetryFailed,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final reason = _failure.databaseReason;
    final (icon, title, body) = switch (reason) {
      null => (
        LucideIcons.refresh_cw,
        l10n.appStartErrorTitle,
        l10n.appStartErrorBody,
      ),
      DatabaseUnavailableReason.temporary => (
        LucideIcons.hard_drive,
        l10n.databaseErrorTitle,
        l10n.databaseErrorBodyTemporary,
      ),
      DatabaseUnavailableReason.diskFull => (
        LucideIcons.hard_drive,
        l10n.databaseErrorTitle,
        l10n.databaseErrorBodyDiskFull,
      ),
      DatabaseUnavailableReason.fileDamaged => (
        LucideIcons.file_x,
        l10n.databaseErrorTitle,
        l10n.databaseErrorBodyDamaged,
      ),
      DatabaseUnavailableReason.unexpected => (
        LucideIcons.download,
        l10n.databaseErrorTitle,
        l10n.databaseErrorBodyUnexpected,
      ),
      DatabaseUnavailableReason.keyUnreadable ||
      DatabaseUnavailableReason.keyDamaged ||
      DatabaseUnavailableReason.keyMismatch => (
        LucideIcons.lock_keyhole,
        l10n.databaseErrorTitle,
        l10n.databaseErrorBody,
      ),
    };
    return Scaffold(
      body: SafeArea(
        // Scrolls at 200% text instead of overflowing (PLAN §12.2).
        child: CenteredScrollView(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(icon, size: 48),
              const SizedBox(height: 16),
              Text(
                title,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                body,
                style: textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('databaseError.retry'),
                onPressed: _busy ? null : _retry,
                child: Text(l10n.actionRetry),
              ),
              if (_offerStartFresh) ...[
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('databaseError.startFresh'),
                  onPressed: _busy ? null : _startFresh,
                  child: Text(l10n.databaseErrorStartFresh),
                ),
              ],
              if (_offerSignInToRestore) ...[
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('databaseError.signInToRestore'),
                  onPressed: _busy ? null : _signInToRestore,
                  child: Text(l10n.databaseErrorSignInToRestore),
                ),
              ],
              if (_setAsideCount > 0) ...[
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('databaseError.setAside'),
                  onPressed: _busy ? null : () => unawaited(_openSetAside()),
                  child: Text(l10n.databaseErrorSetAside),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
