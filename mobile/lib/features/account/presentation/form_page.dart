import 'package:kitaab/core/auth/password_rule.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The layout of the account screens: a title, then the content in one
/// scrolling column with the screen gutter, so 200% text and Nastaliq fit
/// (PLAN §12.2).
class FormPage extends StatelessWidget {
  const new({required this.title, required this.children, super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsetsDirectional.all(AppSpacing.gutter),
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) const SizedBox(height: AppSpacing.lg),
            child,
          ],
        ],
      ),
    ),
  );
}

/// A paragraph of a form's explanation.
class FormText extends StatelessWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: AppTextStyles.of(context).body);
}

/// The live hint under a new password: the rule and the count so far, in
/// code points after NFKC, as the server counts (PLAN §10.2).
String newPasswordHelper(AppLocalizations l10n, String password) =>
    l10n.passwordRuleHelper(
      PasswordRule.minLength,
      PasswordRule.maxLength,
      PasswordRule.count(password),
    );

/// The message for a new password the rule refuses before sending, or null.
String? newPasswordProblem(AppLocalizations l10n, String password) =>
    switch (PasswordRule.problem(password)) {
      PasswordRule.tooShort => l10n.errorPasswordTooShort(
        PasswordRule.minLength,
      ),
      PasswordRule.tooLong => l10n.errorPasswordTooLong(PasswordRule.maxLength),
      PasswordRule.invalid => l10n.errorPasswordInvalid,
      _ => null,
    };
