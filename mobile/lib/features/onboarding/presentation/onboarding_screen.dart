import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/design_system/components/choices.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/money_labels.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/currencies.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/onboarding/application/onboarding.dart';
import 'package:kitaab/features/onboarding/presentation/currency_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Onboarding, steps 1–4 and 7 (PLAN §11.2 wireframe 1, SPEC F1): language,
/// currency, number format, account, and "Help improve the app". No
/// permission prompts. Back goes to the previous step; from the first step
/// it leaves the app.
class OnboardingScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(onboardingFlowProvider);
    final flow = ref.read(onboardingFlowProvider.notifier);
    return PopScope(
      canPop: !state.canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          flow.back();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: state.canGoBack ? BackButton(onPressed: flow.back) : null,
          title: Text(
            l10n.onboardingStep(
              state.step.index + 1,
              OnboardingStep.values.length,
            ),
          ),
          actions: [
            if (state.step.hasSkip)
              TextButton(
                key: const Key('onboarding.skip'),
                onPressed: flow.skip,
                child: Text(l10n.actionSkip),
              ),
          ],
        ),
        // `onboarding.step` tells `tool/memory_check.ps1` that onboarding shows.
        body: Semantics(
          container: true,
          identifier: 'onboarding.step',
          child: SafeArea(
            child: KeyedSubtree(
              key: Key('onboarding.${state.step.name}'),
              child: switch (state.step) {
                OnboardingStep.language => const _LanguageStep(),
                OnboardingStep.currency => _CurrencyStep(state.currency),
                OnboardingStep.numberFormat => _NumberFormatStep(state),
                OnboardingStep.account => const _AccountStep(),
                OnboardingStep.consent => const _ConsentStep(),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A step: its title and content in one scrolling column, the buttons last,
/// so 200% text and Nastaliq fit (PLAN §12.2).
class _StepLayout extends StatelessWidget {
  const new({
    required this.title,
    required this.content,
    required this.buttons,
  });

  final String title;
  final List<Widget> content;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.gutter),
    children: [
      Semantics(
        header: true,
        child: Text(title, style: AppTextStyles.of(context).headline),
      ),
      const SizedBox(height: AppSpacing.lg),
      ...content,
      const SizedBox(height: AppSpacing.xxl),
      for (final (index, button) in buttons.indexed) ...[
        if (index > 0) const SizedBox(height: AppSpacing.md),
        button,
      ],
    ],
  );
}

class _LanguageStep extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final current = ref.watch(appLocaleProvider);
    return _StepLayout(
      title: l10n.onboardingLanguageTitle,
      content: [
        for (final (locale, name) in [
          (AppLocales.english, l10n.languageEnglish),
          (AppLocales.urdu, l10n.languageUrdu),
        ])
          ChoiceTile(
            key: Key('onboarding.language.${locale.languageCode}'),
            title: name,
            selected: locale == current,
            onTap: () => ref.read(appLocaleProvider.notifier).select(locale),
          ),
      ],
      buttons: [
        FilledButton(
          key: const Key('onboarding.continue'),
          onPressed: () =>
              unawaited(ref.read(onboardingFlowProvider.notifier).next()),
          child: Text(l10n.actionContinue),
        ),
      ],
    );
  }
}

class _CurrencyStep extends ConsumerWidget {
  const new(this.code);

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final table = ref.watch(currencyTableProvider).value;
    final currency = table?.tryGet(code);
    return _StepLayout(
      title: l10n.onboardingCurrencyTitle,
      content: [
        Text(l10n.onboardingCurrencyBody),
        const SizedBox(height: AppSpacing.md),
        if (currency == null)
          const Skeleton(lines: 1)
        else
          ChoiceTile(
            key: const Key('onboarding.currency.selected'),
            title: currencyName(l10n, currency),
            subtitle: currencyCodeAndSymbol(currency),
            selected: true,
            onTap: () => _change(context, ref, table!),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('onboarding.currency.change'),
            onPressed: table == null
                ? null
                : () => _change(context, ref, table),
            child: Text(l10n.onboardingChangeCurrency),
          ),
        ),
      ],
      buttons: [
        FilledButton(
          key: const Key('onboarding.continue'),
          onPressed: currency == null
              ? null
              : () =>
                    unawaited(ref.read(onboardingFlowProvider.notifier).next()),
          child: Text(l10n.actionContinue),
        ),
      ],
    );
  }

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    CurrencyTable table,
  ) async {
    final chosen = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => CurrencyPicker(table: table, selected: code),
      ),
    );
    if (chosen != null && ref.context.mounted) {
      ref.read(onboardingFlowProvider.notifier).chooseCurrency(chosen);
    }
  }
}

class _NumberFormatStep extends ConsumerWidget {
  const new(this.state);

  final OnboardingState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final currency = ref
        .watch(currencyTableProvider)
        .value
        ?.tryGet(state.currency);
    final flow = ref.read(onboardingFlowProvider.notifier);
    return _StepLayout(
      title: l10n.numberFormatTitle,
      content: [
        for (final grouping in [
          DigitGrouping.southAsian,
          DigitGrouping.international,
        ])
          ChoiceTile(
            key: Key('onboarding.grouping.${grouping.name}'),
            title: numberGroupingName(l10n, grouping),
            subtitle: currency == null
                ? null
                : numberFormatSample(context, currency, grouping),
            selected: grouping == state.grouping,
            onTap: () => flow.chooseGrouping(grouping),
          ),
      ],
      buttons: [
        FilledButton(
          key: const Key('onboarding.continue'),
          onPressed: () => unawaited(flow.next()),
          child: Text(l10n.actionContinue),
        ),
      ],
    );
  }
}

class _AccountStep extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final auth = ref.watch(authStatusProvider);
    final flow = ref.read(onboardingFlowProvider.notifier);
    final continueButton = FilledButton(
      key: const Key('onboarding.continue'),
      onPressed: () => unawaited(flow.next()),
      child: Text(
        auth is SignedIn
            ? l10n.actionContinue
            : l10n.onboardingStartWithoutAccount,
      ),
    );
    if (auth is SignedIn) {
      final email = ref.watch(accountProfileProvider)?.email;
      return _StepLayout(
        title: l10n.onboardingAccountTitle,
        content: [
          if (email != null) Text(l10n.onboardingSignedInAs(ltrIsolate(email))),
        ],
        buttons: [continueButton],
      );
    }
    return _StepLayout(
      title: l10n.onboardingAccountTitle,
      content: [Text(l10n.onboardingAccountBody)],
      buttons: [
        continueButton,
        OutlinedButton(
          key: const Key('onboarding.signIn'),
          onPressed: () => unawaited(context.push(Routes.signIn)),
          child: Text(l10n.actionSignIn),
        ),
        OutlinedButton(
          key: const Key('onboarding.createAccount'),
          onPressed: () => unawaited(context.push(Routes.createAccount)),
          child: Text(l10n.actionCreateAccount),
        ),
      ],
    );
  }
}

/// "Help improve the app": both answers are a consent record; there is no
/// Skip (owner, 2D addition 2).
class _ConsentStep extends ConsumerStatefulWidget {
  const new();

  @override
  ConsumerState<_ConsentStep> createState() => _ConsentStepState();
}

class _ConsentStepState extends ConsumerState<_ConsentStep> {
  var _busy = false;

  Future<void> _answer({required bool share}) async {
    setState(() => _busy = true);
    try {
      await ref.read(onboardingFlowProvider.notifier).finish(shareUsage: share);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final styles = AppTextStyles.of(context);
    return _StepLayout(
      title: l10n.onboardingConsentTitle,
      content: [
        Text(l10n.onboardingConsentQuestion, style: styles.title),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.consentNeverIncluded),
      ],
      buttons: [
        FilledButton(
          key: const Key('onboarding.consent.yes'),
          onPressed: _busy ? null : () => unawaited(_answer(share: true)),
          child: Text(l10n.onboardingConsentYes),
        ),
        OutlinedButton(
          key: const Key('onboarding.consent.no'),
          onPressed: _busy ? null : () => unawaited(_answer(share: false)),
          child: Text(l10n.onboardingConsentNo),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          ref.watch(crashReportingProvider)
              ? l10n.onboardingCrashReportsOn
              : l10n.onboardingCrashReportsOff,
          style: styles.bodySmall,
        ),
      ],
    );
  }
}
