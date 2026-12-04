import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/design_system/components/centered_scroll_view.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Runs instead of the app when its data can't be opened (ADR-0002, owner,
/// Phase 1). It needs nothing from the database, so it follows the phone's
/// language.
class DatabaseErrorApp extends StatelessWidget {
  const new({required this.onRetry, required this.onStartFresh, super.key});

  final Future<bool> Function() onRetry;
  final Future<bool> Function() onStartFresh;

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
      home: DatabaseErrorScreen(onRetry: onRetry, onStartFresh: onStartFresh),
    );
  }
}

/// "Your data can't be opened right now", with Try again. Only after retries
/// keep failing does it offer to set the data aside and start fresh, and only
/// with a confirmation; it never does that by itself. Phase 2 adds restore
/// from a backup file and resync from the account here.
class DatabaseErrorScreen extends StatefulWidget {
  const new({required this.onRetry, required this.onStartFresh, super.key});

  /// How many failed retries before "Start fresh" is offered.
  static const failedRetriesBeforeStartFresh = 2;

  /// Tries to open the data again; true when the app started.
  final Future<bool> Function() onRetry;

  /// Sets the data aside and starts empty; true when the app started.
  final Future<bool> Function() onStartFresh;

  @override
  State<DatabaseErrorScreen> createState() => _DatabaseErrorScreenState();
}

class _DatabaseErrorScreenState extends State<DatabaseErrorScreen> {
  var _failedRetries = 0;
  var _busy = false;

  bool get _offerStartFresh =>
      _failedRetries >= DatabaseErrorScreen.failedRetriesBeforeStartFresh;

  Future<void> _retry() async {
    await _run(widget.onRetry, countFailure: true);
  }

  Future<void> _startFresh() async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.databaseStartFreshTitle),
        content: Text(l10n.databaseStartFreshBody),
        actions: [
          TextButton(
            key: const Key('databaseError.cancelStartFresh'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            key: const Key('databaseError.confirmStartFresh'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.databaseStartFreshConfirm),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await _run(widget.onStartFresh, countFailure: false);
    }
  }

  Future<void> _run(
    Future<bool> Function() action, {
    required bool countFailure,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final failedText = context.l10n.databaseErrorRetryFailed;
    setState(() => _busy = true);
    var started = false;
    try {
      started = await action();
    } on Object {
      started = false;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      if (!started && countFailure) {
        _failedRetries++;
      }
    });
    if (!started) {
      messenger.showSnackBar(SnackBar(content: Text(failedText)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        // Scrolls at 200% text instead of overflowing (PLAN §12.2).
        child: CenteredScrollView(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(LucideIcons.lock_keyhole, size: 48),
              const SizedBox(height: 16),
              Text(
                l10n.databaseErrorTitle,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.databaseErrorBody,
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
            ],
          ),
        ),
      ),
    );
  }
}
