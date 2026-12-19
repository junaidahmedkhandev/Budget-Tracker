import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/presentation/guest_indicator.dart';
import 'package:material_ui/material_ui.dart';

/// The Reports tab. Its content arrives with its phase (PLAN §19).
class ReportsScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navReports),
        actions: const [GuestIndicator()],
      ),
      body: EmptyState(message: l10n.emptyNothingHereYet),
    );
  }
}
