import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:kitaab/features/account/presentation/account_gate.dart';
import 'package:material_ui/material_ui.dart';

/// The screens a sign-in can pass through, all closed by [closeSignInChain].
///
/// [EmailLinkPage.verifyEmail] isn't one of them: a sign-in opens on top of
/// it only after `verify_requires_sign_in`, and then comes back to it, so it
/// can try its link again.
final Set<String> _chain = {
  Routes.signIn,
  Routes.createAccount,
  Routes.forgotPassword,
  Routes.checkEmail,
  Routes.pasteLink,
  // "This account was deleted" isn't true for the account now signed in.
  Routes.accountDeleted,
  for (final page in EmailLinkPage.values)
    if (page != EmailLinkPage.verifyEmail) page.route,
};

/// After a sign-in, from any of its screens: closes the whole chain and shows
/// the screen that opened it, or Home when there is none. An account screen
/// of an earlier session isn't such a screen: it closes too, down to Account.
void closeSignInChain(BuildContext context) {
  final router = GoRouter.of(context);
  String top() =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;
  while (_chain.contains(top()) || AccountGate.locations.contains(top())) {
    if (!router.canPop()) {
      router.go(Routes.home);
      return;
    }
    router.pop();
  }
}
