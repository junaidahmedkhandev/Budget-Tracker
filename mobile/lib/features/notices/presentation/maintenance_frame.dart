import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/config/maintenance.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/notices/presentation/server_text.dart';
import 'package:material_ui/material_ui.dart';

/// Puts the maintenance banner above [child] while the server is under
/// maintenance (owner, 2D answer 5): the tabs and the sign-in screens. It
/// doesn't block anything: everything on the phone keeps working.
///
/// The tree keeps its shape either way, so [child] (the tabs' navigators)
/// keeps its state when the banner comes and goes. With the banner, [child]
/// no longer pads for the status bar: the banner does.
class MaintenanceFrame extends ConsumerWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(maintenanceProvider);
    final message = notice?.message;
    // Its own Material: over a routed screen (sign in) the banner sits
    // outside that screen's Scaffold.
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notice == null)
            const SizedBox.shrink()
          else
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.gutter,
                  AppSpacing.sm,
                  AppSpacing.gutter,
                  0,
                ),
                child: NoticeBanner(
                  key: const Key('maintenance.banner'),
                  tone: NoticeTone.warning,
                  message: message == null
                      ? context.l10n.maintenanceDefault
                      : serverText(
                          message,
                          Localizations.localeOf(context).languageCode,
                        ),
                ),
              ),
            ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: notice != null,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
