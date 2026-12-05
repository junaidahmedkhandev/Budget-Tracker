import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// The Home tab. Its content arrives with its phase (PLAN §19).
class HomeScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.navHome)),
      body: EmptyState(message: l10n.emptyNothingHereYet),
    );
  }
}
