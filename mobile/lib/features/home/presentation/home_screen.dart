import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/presentation/account_notice.dart';
import 'package:kitaab/features/account/presentation/guest_indicator.dart';
import 'package:material_ui/material_ui.dart';

/// The Home tab. Its content arrives with its phase (PLAN §19); from 2C it
/// shows the account's notice (an unconfirmed address, an ended session).
class HomeScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navHome),
        actions: const [GuestIndicator()],
      ),
      // Scrolls, so a notice taller than the screen (Urdu at 200% text)
      // never overflows; without one, the empty state fills the body.
      body: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(
            child: AccountNotice(
              padding: EdgeInsetsDirectional.fromSTEB(
                AppSpacing.gutter,
                AppSpacing.sm,
                AppSpacing.gutter,
                0,
              ),
            ),
          ),
          SliverFillRemaining(
            child: EmptyState(message: l10n.emptyNothingHereYet),
          ),
        ],
      ),
    );
  }
}
