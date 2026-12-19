import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/components/amount_keypad.dart';
import 'package:kitaab/core/design_system/components/amount_text.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/centered_scroll_view.dart';
import 'package:kitaab/core/design_system/components/choices.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/design_system/components/list_items.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:material_ui/material_ui.dart';

/// Every design-system component with sample data, for the dev-only
/// gallery and the golden tests (PLAN §19 Phase 1 item 8). Dev-only: the
/// sample text isn't localized. Urdu samples use names from PLAN §6.9.
abstract final class GallerySamples {
  static const _pkr = Currency(
    code: 'PKR',
    exponent: 2,
    symbol: 'Rs',
    name: 'Pakistani Rupee',
  );

  static Money _rs(int rupees) => Money.of(rupees * 100, _pkr);

  /// Name, and a builder that gets whether the layout is Urdu.
  static final List<(String, Widget Function({required bool urdu}))>
  sections = [
    (
      'AmountText',
      ({required urdu}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        // The default display: no paisa for PKR (SPEC F33).
        children: [
          AmountText(_rs(185000), size: AmountSize.display),
          AmountText(_rs(1250), kind: AmountKind.income),
          AmountText(_rs(-340), kind: AmountKind.expense),
          AmountText(_rs(5000), kind: AmountKind.transfer),
          // The South Asian grouping setting, paisa still off.
          AmountText(
            _rs(1234567),
            options: const MoneyFormatOptions(
              grouping: DigitGrouping.southAsian,
              decimals: false,
            ),
          ),
          // The user turned paisa on (MoneyFormatOptions' decimals default).
          AmountText(
            Money.of(-125075, _pkr),
            kind: AmountKind.expense,
            options: const MoneyFormatOptions(),
          ),
          AmountText(_rs(98765), hidden: true),
        ],
      ),
    ),
    (
      'AmountKeypad',
      ({required urdu}) => AmountKeypad(onKey: (_) {}, currency: _pkr),
    ),
    (
      'CategoryTile',
      // Tiles grow with their text, so 200% text and Nastaliq's tall lines
      // fit (PLAN §12.2). The Phase 4 category grid must do the same.
      ({required urdu}) => Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final (icon, english, urduName, selected) in const [
            (LucideIcons.shopping_basket, 'Groceries', 'کریانہ', true),
            (
              LucideIcons.wallet,
              'Mobile load and packages',
              'موبائل لوڈ اور پیکجز',
              false,
            ),
            (LucideIcons.receipt, 'Electricity', 'بجلی', false),
          ])
            SizedBox(
              width: 112,
              child: CategoryTile(
                icon: icon,
                name: urdu ? urduName : english,
                selected: selected,
                onTap: () {},
              ),
            ),
        ],
      ),
    ),
    (
      'TransactionRow',
      ({required urdu}) => Column(
        children: [
          TransactionRow(
            icon: LucideIcons.shopping_basket,
            title: urdu ? 'کریانہ' : 'Groceries',
            subtitle: urdu ? 'نقد · دودھ اور انڈے' : 'Cash · milk and eggs',
            amount: _rs(-1250),
            kind: AmountKind.expense,
            hasAttachment: true,
          ),
          TransactionRow(
            icon: LucideIcons.wallet,
            title: urdu ? 'تنخواہ' : 'Salary',
            subtitle: urdu ? 'بینک' : 'Bank',
            amount: _rs(185000),
            kind: AmountKind.income,
            pending: true,
          ),
        ],
      ),
    ),
    (
      'BudgetBar',
      ({required urdu}) => const Column(
        children: [
          BudgetBar(spentFraction: 0.45, paceFraction: 0.6),
          SizedBox(height: AppSpacing.lg),
          BudgetBar(spentFraction: 1.2, paceFraction: 0.8),
        ],
      ),
    ),
    (
      'StatTile',
      ({required urdu}) {
        final tiles = [
          StatTile(
            label: urdu ? 'آمدن' : 'Income',
            amount: _rs(185000),
            kind: AmountKind.income,
          ),
          StatTile(
            label: urdu ? 'خرچ' : 'Spending',
            amount: _rs(-64250),
            kind: AmountKind.expense,
          ),
        ];
        // Side by side only when every amount fits its half at full size;
        // otherwise one per row, so no amount shrinks (the rule for the
        // Phase 2 home screen).
        return LayoutBuilder(
          builder: (context, constraints) {
            final half = (constraints.maxWidth - AppSpacing.sm) / 2;
            if (tiles.every((tile) => tile.naturalWidth(context) <= half)) {
              return Row(
                children: [
                  Expanded(child: tiles[0]),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: tiles[1]),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tiles[0],
                const SizedBox(height: AppSpacing.sm),
                tiles[1],
              ],
            );
          },
        );
      },
    ),
    (
      'States',
      ({required urdu}) => Column(
        children: [
          SizedBox(
            height: 160,
            child: EmptyState(
              message: urdu ? 'یہاں ابھی کچھ نہیں ہے' : 'Nothing here yet',
            ),
          ),
          SizedBox(
            height: 200,
            child: ErrorState(
              message: urdu ? 'لوڈ نہیں ہو سکا' : "Couldn't load this",
              onRetry: () {},
            ),
          ),
          const Skeleton(),
        ],
      ),
    ),
    (
      'SyncStatusIndicator',
      ({required urdu}) => const Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.sm,
        children: [
          SyncStatusIndicator(status: SyncStatus.synced),
          SyncStatusIndicator(status: SyncStatus.syncing),
          SyncStatusIndicator(status: SyncStatus.pending, pendingCount: 3),
          SyncStatusIndicator(status: SyncStatus.offline),
          SyncStatusIndicator(status: SyncStatus.error),
        ],
      ),
    ),
    (
      'SettingsTile',
      ({required urdu}) => Column(
        children: [
          SectionHeader(urdu ? 'ترتیبات' : 'Settings'),
          SettingsTile(
            icon: LucideIcons.languages,
            title: urdu ? 'زبان' : 'Language',
            subtitle: urdu ? 'اردو' : 'English',
            onTap: () {},
          ),
          SettingsSwitchTile(
            icon: LucideIcons.bug,
            title: urdu ? 'کریش رپورٹس بھیجیں' : 'Send crash reports',
            value: true,
            onChanged: (_) {},
          ),
          SettingsTile(
            icon: LucideIcons.log_out,
            title: urdu ? 'سائن آؤٹ کریں' : 'Sign out',
            onTap: () {},
          ),
          SettingsTile(
            icon: LucideIcons.trash,
            title: urdu ? 'اکاؤنٹ حذف کریں' : 'Delete account',
            destructive: true,
            onTap: () {},
          ),
        ],
      ),
    ),
    (
      'ChoiceTile',
      ({required urdu}) => Column(
        children: [
          ChoiceTile(
            title: urdu ? 'لاکھ اور کروڑ' : 'Lakh and crore',
            subtitle: 'Rs 12,34,567',
            selected: false,
            onTap: () {},
          ),
          ChoiceTile(
            title: urdu ? 'بین الاقوامی' : 'International',
            subtitle: 'Rs 1,234,567',
            selected: true,
            onTap: () {},
          ),
        ],
      ),
    ),
    (
      'HeaderChip',
      ({required urdu}) => Wrap(
        children: [
          HeaderChip(
            icon: LucideIcons.cloud_off,
            label: urdu ? 'بیک اپ نہیں ہوا' : 'Not backed up',
            warning: true,
            onTap: () {},
          ),
          HeaderChip(
            icon: LucideIcons.info,
            label: urdu ? 'معلومات' : 'Information',
            onTap: () {},
          ),
        ],
      ),
    ),
    (
      'Buttons and fields',
      ({required urdu}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: () {},
            child: Text(urdu ? 'محفوظ کریں' : 'Save'),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(
            onPressed: () {},
            child: Text(urdu ? 'منسوخ کریں' : 'Cancel'),
          ),
          TextButton(
            onPressed: () {},
            child: Text(urdu ? 'سب دیکھیں' : 'See all'),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: urdu ? 'نوٹ' : 'Note',
            helper: urdu ? 'اختیاری' : 'Optional',
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: urdu ? 'نام' : 'Name',
            error: urdu ? 'نام ضروری ہے' : 'A name is needed',
          ),
        ],
      ),
    ),
    (
      'PasswordField',
      // The sample's controllers live as long as the gallery: it's dev-only.
      ({required urdu}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PasswordField(
            label: urdu ? 'پاس ورڈ' : 'Password',
            controller: TextEditingController(text: 'sample password'),
          ),
          const SizedBox(height: AppSpacing.sm),
          PasswordField(
            label: urdu ? 'نیا پاس ورڈ' : 'New password',
            controller: TextEditingController(text: 'short'),
            newPassword: true,
            error: urdu
                ? 'کم از کم 10 حروف ہونے چاہئیں'
                : 'Use at least 10 characters',
          ),
        ],
      ),
    ),
    (
      'NoticeBanner',
      ({required urdu}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBanner(
            title: urdu
                ? 'اپنے ای میل ایڈریس کی تصدیق کریں'
                : 'Confirm your email',
            message: urdu ? 'ہم نے ایک لنک بھیجا ہے۔' : 'We sent you a link.',
            actions: [
              TextButton(
                onPressed: () {},
                child: Text(urdu ? 'دوبارہ بھیجیں' : 'Send again'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          NoticeBanner(
            tone: NoticeTone.warning,
            message: urdu ? 'آپ کا سیشن ختم ہو گیا۔' : 'Your session ended.',
          ),
          const SizedBox(height: AppSpacing.sm),
          NoticeBanner(
            tone: NoticeTone.error,
            message: urdu
                ? 'ای میل یا پاس ورڈ درست نہیں۔'
                : "The email or password isn't right.",
          ),
          const SizedBox(height: AppSpacing.sm),
          NoticeBanner(
            title: urdu ? 'نیا ورژن' : 'A new version',
            message: urdu
                ? 'پلے اسٹور پر ایک نیا ورژن موجود ہے۔'
                : 'A new version is on the Play Store.',
            onDismiss: () {},
          ),
        ],
      ),
    ),
    (
      'ProgressButton',
      // The busy state's spinner never settles, so it isn't sampled here.
      ({required urdu}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProgressButton(
            label: urdu ? 'سائن اِن' : 'Sign in',
            onPressed: () {},
          ),
          const SizedBox(height: AppSpacing.sm),
          ProgressButton(
            label: urdu ? 'سائن اِن' : 'Sign in',
            onPressed: () {},
            waitSeconds: 27,
          ),
          const SizedBox(height: AppSpacing.sm),
          ProgressButton(
            label: urdu ? 'میرا اکاؤنٹ حذف کریں' : 'Delete my account',
            destructive: true,
            onPressed: () {},
          ),
          const SizedBox(height: AppSpacing.sm),
          ProgressButton(
            label: urdu ? 'Google کے ساتھ جاری رکھیں' : 'Continue with Google',
            outlined: true,
            onPressed: () {},
          ),
        ],
      ),
    ),
    (
      'CenteredScrollView',
      ({required urdu}) => SizedBox(
        height: 160,
        child: CenteredScrollView(
          child: Text(
            urdu
                ? 'یہ متن درمیان میں رہتا ہے، اور لمبا ہو تو اسکرول ہوتا ہے۔'
                : 'This text stays centred, and scrolls when it is too tall.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
    (
      'AppBottomNav',
      ({required urdu}) => AppBottomNav(
        selectedIndex: 0,
        onSelected: (_) {},
        destinations: [
          AppNavDestination(
            icon: LucideIcons.house,
            label: urdu ? 'ہوم' : 'Home',
          ),
          AppNavDestination(
            icon: LucideIcons.receipt,
            label: urdu ? 'لین دین' : 'Transactions',
          ),
          AppNavDestination(
            icon: LucideIcons.plus,
            label: urdu ? 'شامل کریں' : 'Add',
            isAdd: true,
          ),
          AppNavDestination(
            icon: LucideIcons.chart_pie,
            label: urdu ? 'رپورٹس' : 'Reports',
          ),
          AppNavDestination(
            icon: LucideIcons.ellipsis,
            label: urdu ? 'مزید' : 'More',
          ),
        ],
      ),
    ),
  ];
}
