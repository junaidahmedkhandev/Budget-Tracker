import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:material_ui/material_ui.dart';

/// Settings › Set-aside data: the screen below, on the running app's data.
class SetAsideDataRoute extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SetAsideDataScreen(
    data: ref.watch(setAsideDataProvider),
    // Settings' row shows only while something is set aside.
    onChanged: () => ref.invalidate(setAsideFilesProvider),
  );
}

/// The data the app set aside on this phone instead of deleting it (2C plan
/// §2.3, ADR-0002): each file with when and why it was set aside and its
/// size. Restore makes one the current data, and the app restarts on it;
/// Delete removes it and its key for good. Both ask first. It needs nothing
/// from the database, so the error screen shows it too.
class SetAsideDataScreen extends StatefulWidget {
  const new({required this.data, this.onChanged, super.key});

  final SetAsideData data;

  /// After a file was deleted.
  final VoidCallback? onChanged;

  @override
  State<SetAsideDataScreen> createState() => _SetAsideDataScreenState();
}

class _SetAsideDataScreenState extends State<SetAsideDataScreen> {
  late Future<List<SetAsideFile>> _files = widget.data.list();
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.setAsideTitle)),
      body: FutureBuilder(
        future: _files,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ErrorState(
              key: const Key('setAside.failed'),
              message: l10n.setAsideFailed,
              onRetry: _reload,
            );
          }
          final files = snapshot.data;
          if (files == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (files.isEmpty) {
            return EmptyState(
              key: const Key('setAside.empty'),
              icon: LucideIcons.archive,
              message: l10n.setAsideEmpty,
            );
          }
          return ListView(
            padding: const EdgeInsetsDirectional.all(AppSpacing.gutter),
            children: [
              Text(l10n.setAsideBody),
              for (final (index, file) in files.indexed) ...[
                const SizedBox(height: AppSpacing.lg),
                _SetAsideCard(
                  index: index,
                  file: file,
                  busy: _busy,
                  onRestore: () => unawaited(_restore(file)),
                  onDelete: () => unawaited(_delete(file)),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _reload() {
    final files = widget.data.list();
    setState(() {
      _files = files;
    });
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    required String key,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              key: const Key('setAside.cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.l10n.actionCancel),
            ),
            TextButton(
              key: Key(key),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _restore(SetAsideFile file) async {
    final l10n = context.l10n;
    final confirmed = await _confirm(
      title: l10n.setAsideRestoreTitle,
      body: l10n.setAsideRestoreBody,
      action: l10n.actionRestore,
      key: 'setAside.confirmRestore',
    );
    if (!confirmed || !mounted) {
      return;
    }
    setState(() => _busy = true);
    final RestoreOutcome outcome;
    try {
      outcome = await widget.data.restore(file.file);
    } on Object {
      _done(l10n.setAsideFailed);
      return;
    }
    switch (outcome) {
      case RestoreStarted():
        // The app restarted on it: this screen is gone.
        break;
      case RestoreRefused(:final problem):
        _done(
          problem == SetAsideRestoreProblem.keyUnreadable
              ? l10n.setAsideKeyUnreadable
              : l10n.setAsideRestoreRefused,
        );
      case RestoreFailed(:final failure):
        // Back to the error screen, which shows why.
        if (mounted) {
          Navigator.of(context).pop<StartupFailure>(failure);
        }
    }
  }

  Future<void> _delete(SetAsideFile file) async {
    final l10n = context.l10n;
    final confirmed = await _confirm(
      title: l10n.setAsideDeleteTitle,
      body: l10n.setAsideDeleteBody,
      action: l10n.actionDelete,
      key: 'setAside.confirmDelete',
    );
    if (!confirmed || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.data.delete(file.file);
    } on Object {
      _done(l10n.setAsideFailed);
      return;
    }
    widget.onChanged?.call();
    _done(l10n.setAsideDeleted);
    _reload();
  }

  void _done(String message) {
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SetAsideCard extends StatelessWidget {
  const new({
    required this.index,
    required this.file,
    required this.busy,
    required this.onRestore,
    required this.onDelete,
  });

  final int index;
  final SetAsideFile file;
  final bool busy;
  final VoidCallback onRestore;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      key: Key('setAside.$index'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(switch (file.at) {
              final at? => l10n.setAsideAt(_when(context, at)),
              null => l10n.setAsideAtUnknown,
            }, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(_reason(l10n, file.reason)),
            Text(l10n.setAsideSize(ltrIsolate(_size(l10n, file.bytes)))),
            if (!file.hasKey) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.setAsideNoKey,
                key: Key('setAside.$index.noKey'),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  key: Key('setAside.$index.delete'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: busy ? null : onDelete,
                  child: Text(l10n.actionDelete),
                ),
                if (file.hasKey)
                  OutlinedButton(
                    key: Key('setAside.$index.restore'),
                    onPressed: busy ? null : onRestore,
                    child: Text(l10n.actionRestore),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _when(BuildContext context, DateTime at) {
    final local = at.toLocal();
    final material = MaterialLocalizations.of(context);
    return '${material.formatMediumDate(local)}, '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  static String _reason(AppLocalizations l10n, SetAsideReason reason) =>
      switch (reason) {
        SetAsideReason.startFresh => l10n.setAsideReasonStartFresh,
        SetAsideReason.keyAbsent => l10n.setAsideReasonKeyAbsent,
        SetAsideReason.legacy => l10n.setAsideReasonLegacy,
        SetAsideReason.replaced => l10n.setAsideReasonReplaced,
        SetAsideReason.recordRebuilt => l10n.setAsideReasonRecordRebuilt,
      };

  /// Whole kilobytes under 1 MB, then megabytes with one decimal, in
  /// integer arithmetic.
  static String _size(AppLocalizations l10n, int bytes) {
    const megabyte = 1024 * 1024;
    if (bytes < megabyte) {
      return l10n.sizeKilobytes('${(bytes + 1023) ~/ 1024}');
    }
    final tenths = (bytes * 10 + megabyte ~/ 2) ~/ megabyte;
    return l10n.sizeMegabytes('${tenths ~/ 10}.${tenths % 10}');
  }
}
