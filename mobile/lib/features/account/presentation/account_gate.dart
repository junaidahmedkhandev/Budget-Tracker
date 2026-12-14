import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/account/presentation/account_notice.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:material_ui/material_ui.dart';

/// The account action screens show [child] only while signed in. When the
/// session ends on one of them (the fifth wrong re-auth password, a session
/// revoked elsewhere), it says so in place, with the way to sign in again,
/// instead of leaving a form that can't be sent. It never navigates: a
/// deleted account is taken to its own screen by the router.
class AccountGate extends ConsumerWidget {
  const new({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStatusProvider);
    if (auth is SignedIn) {
      return child;
    }
    return FormPage(
      title: title,
      children: [
        const AccountNotice(),
        if (auth is SignedOut) FormText(context.l10n.accountSignedOutBody),
      ],
    );
  }
}

/// Fetches the account again, for a screen that learned it changed (an
/// address the server says isn't confirmed); a failure keeps the cached one.
Future<void> refreshProfileQuietly(WidgetRef ref) async {
  try {
    await ref.read(accountProfileProvider.notifier).refresh();
  } on ApiProblem {
    // The cached profile stays; the account screen asks again.
  }
}
