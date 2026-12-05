import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// The add-transaction screen, opened over the tabs. Fast entry arrives in
/// Phase 4 (F11).
class AddTransactionScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.addTransactionTitle),
        leading: IconButton(
          icon: const Icon(LucideIcons.x),
          tooltip: l10n.actionClose,
          onPressed: () => context.pop(),
        ),
      ),
      body: EmptyState(message: l10n.emptyNothingHereYet),
    );
  }
}
