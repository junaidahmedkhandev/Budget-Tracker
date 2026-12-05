import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/design_system/components/centered_scroll_view.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

part 'forced_update_screen.g.dart';

/// Opens a store page outside the app; false when nothing can open it.
typedef StoreLauncher = Future<bool> Function(Uri page);

@Riverpod(keepAlive: true)
StoreLauncher storeLauncher(Ref ref) =>
    (page) => launchUrl(page, mode: LaunchMode.externalApplication);

/// Shown instead of the app when this version is no longer supported
/// (PLAN §10.1, §11.1). Nothing else is reachable until the app is updated or
/// the server lowers the minimum.
class ForcedUpdateScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              const Icon(LucideIcons.smartphone, size: 48),
              const SizedBox(height: 16),
              Text(
                l10n.forcedUpdateTitle,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.forcedUpdateBody,
                style: textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('forcedUpdate.update'),
                onPressed: () => _openStore(context, ref),
                child: Text(l10n.forcedUpdateAction),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openStore(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = context.l10n.forcedUpdateStoreUnavailable;
    var opened = false;
    try {
      opened = await ref.read(storeLauncherProvider)(
        ref.read(appInfoProvider).storePage,
      );
    } on Exception {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
