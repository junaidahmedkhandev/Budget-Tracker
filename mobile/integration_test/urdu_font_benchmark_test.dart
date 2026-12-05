import 'package:flutter/foundation.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/design_system/components/amount_text.dart';
import 'package:kitaab/core/design_system/components/list_items.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:material_ui/material_ui.dart';

/// The Urdu typeface benchmark (ADR-0015, PLAN §13): the three dense screens
/// with the longest Urdu names and notes, scrolled in profile mode on the
/// development phone (the 2–4 GB reference phone before release), first in
/// Noto Nastaliq Urdu and then in Noto Naskh
/// Arabic. The rule: if the 90th-percentile frame time is over 16 ms (or the
/// jank is visible), lists, tables and the category grid use Naskh.
///
/// The screens are stand-ins built from the design-system components, since
/// the real ones arrive in Phases 4 and 6:
/// - a 200-row transaction list (TransactionRow)
/// - the category grid (CategoryTile, rows of three that grow with the text)
/// - a report table (200 rows: category, count and amount)
///
/// Naskh keeps Nastaliq's sizes and line heights, so only the font differs.
///
/// `--no-dds` is needed: `watchPerformance` connects to the VM service itself
/// to count garbage collections.
///
/// ```sh
/// flutter drive --profile --no-dds --flavor dev \
///   --dart-define-from-file=config/dev.json \
///   --driver=test_driver/integration_test.dart \
///   --target=integration_test/urdu_font_benchmark_test.dart -d SERIAL
/// ```
///
/// The summaries land in `build/integration_response_data.json`.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    // Frames are scheduled as the engine and the device need, like the app
    // (Flutter's own macrobenchmarks do the same).
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.benchmarkLive;

  testWidgets('Urdu typeface benchmark (ADR-0015)', (tester) async {
    final results = <String, Object?>{
      'kMode': kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug'),
    };

    Future<void> measure(String key, _Font font, _Screen screen) async {
      await tester.pumpWidget(_BenchmarkApp(font: font, screen: screen));
      await tester.pumpAndSettle();
      final scrollable = find.byType(Scrollable).first;
      await binding.watchPerformance(() async {
        // Steady scrolling, like reading down a list...
        for (var i = 0; i < 3; i++) {
          await tester.timedDrag(
            scrollable,
            const Offset(0, -1500),
            const Duration(milliseconds: 1500),
          );
          await tester.pumpAndSettle();
        }
        // ...then fast flings to the end and back to the top.
        for (final dy in const [-6000.0, -6000.0, 6000.0, 6000.0, 6000.0]) {
          await tester.fling(scrollable, Offset(0, dy), 6000);
          await tester.pumpAndSettle();
        }
      }, reportKey: key);
      results[key] = _trim(binding.reportData![key] as Map<String, dynamic>);
    }

    // Warm-up in English, not reported: shaders, Inter and the icons.
    await measure('warmup', _Font.latin, _Screen.list);
    results.remove('warmup');

    for (final font in [_Font.nastaliq, _Font.naskh]) {
      for (final screen in _Screen.values) {
        await measure('${font.name}.${screen.name}', font, screen);
      }
    }

    binding.reportData = {'urduFontBenchmark': results};
    // ignore: avoid_print, the numbers go into ADR-0015.
    print('urdu font benchmark: $results');
  }, semanticsEnabled: false);
}

enum _Font { latin, nastaliq, naskh }

enum _Screen { list, grid, table }

/// The summary without the per-frame lists.
Map<String, Object?> _trim(Map<String, dynamic> summary) => {
  for (final key in const [
    'frame_count',
    'average_frame_build_time_millis',
    '90th_percentile_frame_build_time_millis',
    '99th_percentile_frame_build_time_millis',
    'worst_frame_build_time_millis',
    'missed_frame_build_budget_count',
    'average_frame_rasterizer_time_millis',
    '90th_percentile_frame_rasterizer_time_millis',
    '99th_percentile_frame_rasterizer_time_millis',
    'worst_frame_rasterizer_time_millis',
    'missed_frame_rasterizer_budget_count',
    'new_gen_gc_count',
    'old_gen_gc_count',
  ])
    key: summary[key],
};

class _BenchmarkApp extends StatelessWidget {
  const new({required this.font, required this.screen});

  final _Font font;
  final _Screen screen;

  @override
  Widget build(BuildContext context) {
    final urdu = font != _Font.latin;
    final locale = urdu ? AppLocales.urdu : AppLocales.english;
    var theme = buildAppTheme(
      brightness: Brightness.light,
      languageCode: locale.languageCode,
    );
    if (font == _Font.naskh) {
      final naskh = _withUrduFamily(
        theme.extension<AppTextStyles>()!,
        AppFonts.urduDense,
      );
      theme = theme.copyWith(
        extensions: [theme.extension<AppColors>()!, naskh],
        textTheme: naskh.toTextTheme(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AppLocales.supported,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: theme,
      home: Scaffold(
        body: SafeArea(
          child: switch (screen) {
            _Screen.list => _TransactionList(urdu: urdu),
            _Screen.grid => _CategoryGrid(urdu: urdu),
            _Screen.table => _ReportTable(urdu: urdu),
          },
        ),
      ),
    );
  }
}

AppTextStyles _withUrduFamily(AppTextStyles styles, String family) {
  TextStyle swap(TextStyle style) => style.fontFamily == AppFonts.urdu
      ? style.copyWith(fontFamily: family)
      : style;
  return AppTextStyles(
    amountDisplay: swap(styles.amountDisplay),
    amountLarge: swap(styles.amountLarge),
    amount: swap(styles.amount),
    headline: swap(styles.headline),
    title: swap(styles.title),
    titleSmall: swap(styles.titleSmall),
    body: swap(styles.body),
    bodySmall: swap(styles.bodySmall),
    label: swap(styles.label),
    caption: swap(styles.caption),
  );
}

const _pkr = Currency(
  code: 'PKR',
  exponent: 2,
  symbol: 'Rs',
  name: 'Pakistani Rupee',
);

/// The longest seeded category names (PLAN §6.9), Urdu and English.
const List<(IconData, String, String)> _categories = [
  (LucideIcons.car, 'پیٹرول اور ٹرانسپورٹ', 'Fuel & transport'),
  (LucideIcons.smartphone, 'موبائل لوڈ اور انٹرنیٹ', 'Mobile load & internet'),
  (LucideIcons.signal, 'موبائل لوڈ اور پیکجز', 'Mobile load & packages'),
  (
    LucideIcons.graduation_cap,
    'اسکول فیس اور تعلیم',
    'School fees & education',
  ),
  (LucideIcons.heart_pulse, 'صحت اور دوائیں', 'Health & medicine'),
  (LucideIcons.shirt, 'کپڑے اور خریداری', 'Clothes & shopping'),
  (LucideIcons.gift, 'تحفے اور شادیاں', 'Gifts & weddings'),
  (LucideIcons.coffee, 'چائے اور اسنیکس', 'Chai & snacks'),
  (LucideIcons.wrench, 'گاڑی کی مرمت', 'Vehicle maintenance'),
  (LucideIcons.scale, 'بیلنس ایڈجسٹمنٹ', 'Balance adjustment'),
  (LucideIcons.carrot, 'سبزی اور پھل', 'Sabzi & fruit'),
  (LucideIcons.sparkles, 'ذاتی نگہداشت', 'Personal care'),
  (LucideIcons.hand_coins, 'زکوٰۃ', 'Zakat'),
  (LucideIcons.plane, 'سفر و سیاحت', 'Travel'),
];

/// Long notes, as people write them, with the account first.
const List<(String, String)> _notes = [
  (
    'نقد · بچوں کے اسکول کی کتابیں، یونیفارم اور اگلے مہینے کی وین کی فیس',
    'Cash · School books, uniforms and next month’s van fee for the kids',
  ),
  (
    'میزان بینک · امی کی دوائیں اور ڈاکٹر صاحب کی فیس، شوکت خانم لیبارٹری',
    'Meezan Bank · Ammi’s medicines and the doctor’s fee, Shaukat Khanum lab',
  ),
  (
    'جاز کیش · کمیٹی کی تیسری قسط، خالہ کے گھر جمع کروائی',
    'JazzCash · Third committee instalment, paid at Khala’s house',
  ),
  (
    'ایزی پیسہ · شادی کا تحفہ اور مہندی کے کپڑوں کی سلائی',
    'Easypaisa · Wedding gift and stitching for the mehndi clothes',
  ),
];

Money _amount(int i) => Money.of(-((i * 7919) % 9000000 + 15000), _pkr);

class _TransactionList extends StatelessWidget {
  const new({required this.urdu});

  final bool urdu;

  @override
  Widget build(BuildContext context) => ListView.builder(
    itemCount: 200,
    itemBuilder: (context, i) {
      final (icon, urduName, englishName) = _categories[i % _categories.length];
      final (urduNote, englishNote) = _notes[i % _notes.length];
      return TransactionRow(
        icon: icon,
        title: urdu ? urduName : englishName,
        subtitle: urdu ? urduNote : englishNote,
        amount: _amount(i),
        kind: AmountKind.expense,
        pending: i % 5 == 0,
        hasAttachment: i % 3 == 0,
        onTap: () {},
      );
    },
  );
}

class _CategoryGrid extends StatelessWidget {
  const new({required this.urdu});

  final bool urdu;

  static const _perRow = 3;
  static const _rows = 40;

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.all(AppSpacing.gutter),
    itemCount: _rows,
    itemBuilder: (context, row) => Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var column = 0; column < _perRow; column++) ...[
              if (column > 0) const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final index = row * _perRow + column;
                    final (icon, urduName, englishName) =
                        _categories[index % _categories.length];
                    return CategoryTile(
                      icon: icon,
                      name: urdu ? urduName : englishName,
                      selected: index == 4,
                      onTap: () {},
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _ReportTable extends StatelessWidget {
  const new({required this.urdu});

  final bool urdu;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final styles = AppTextStyles.of(context);
    return ListView.separated(
      itemCount: 200,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final (_, urduName, englishName) = _categories[i % _categories.length];
        final count = (i * 37) % 120 + 1;
        return Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.gutter,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      urdu ? urduName : englishName,
                      style: styles.body.copyWith(color: colors.onSurface),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      urdu ? '$count لین دین' : '$count transactions',
                      style: styles.caption.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              AmountText(_amount(i), kind: AmountKind.expense),
            ],
          ),
        );
      },
    );
  }
}
