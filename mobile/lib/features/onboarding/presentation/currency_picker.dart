import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/choices.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/money_labels.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:material_ui/material_ui.dart';

/// The currencies matching [query]: by code, the table's English name, or
/// the name the app shows ([nameOf]), ignoring case. An empty query keeps
/// them all, in the table's order.
List<Currency> filterCurrencies(
  List<Currency> currencies,
  String query,
  String Function(Currency currency) nameOf,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) {
    return currencies;
  }
  return [
    for (final currency in currencies)
      if (currency.code.toLowerCase().contains(q) ||
          currency.name.toLowerCase().contains(q) ||
          nameOf(currency).toLowerCase().contains(q))
        currency,
  ];
}

/// A searchable list of the bundled currencies (onboarding's "Change
/// currency…"). Pops with the chosen code.
class CurrencyPicker extends StatefulWidget {
  const new({required this.table, required this.selected, super.key});

  final CurrencyTable table;

  /// The code chosen now.
  final String selected;

  @override
  State<CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<CurrencyPicker> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final matches = filterCurrencies(
      widget.table.all,
      _query,
      (currency) => currencyName(l10n, currency),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.currencyPickerTitle)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.all(AppSpacing.gutter),
              child: AppTextField(
                key: const Key('currencyPicker.search'),
                label: l10n.currencyPickerSearch,
                suffix: const Icon(LucideIcons.search),
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? EmptyState(message: l10n.currencyPickerNone)
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final currency = matches[index];
                        return ChoiceTile(
                          key: Key('currencyPicker.${currency.code}'),
                          title: currencyName(l10n, currency),
                          subtitle: currencyCodeAndSymbol(currency),
                          selected: currency.code == widget.selected,
                          onTap: () => Navigator.of(context).pop(currency.code),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
