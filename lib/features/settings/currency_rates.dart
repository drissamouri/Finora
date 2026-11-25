import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/exchange_rates.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';

class CurrencyRates extends ConsumerWidget {
  const CurrencyRates({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) return const SizedBox.shrink();
    final rates = snapshot.exchangeRates;
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Exchange rates', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text(
            'Combined reports use the latest rate on or before each posting or balance date. '
            'A rate works in both directions.',
          ),
          for (final rate in rates)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(rate.description),
              subtitle: Text(dateKey(rate.effectiveOn)),
              onTap: () => showEditor<bool>(
                context,
                _ExchangeRateEditor(
                  reportingCurrency: snapshot.currency,
                  existing: rates,
                  rate: rate,
                ),
              ),
              trailing: IconButton(
                tooltip: 'Remove ${rate.base}/${rate.quote} exchange rate',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _remove(context, ref, rate),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
              onPressed: () => showEditor<bool>(
                context,
                _ExchangeRateEditor(
                  reportingCurrency: snapshot.currency,
                  existing: rates,
                ),
              ),
              label: const Text('Add exchange rate'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    ExchangeRate rate,
  ) async {
    if (!await confirmAction(
      context,
      'Remove exchange rate?',
      'Combined reports will be recalculated.',
      'Remove',
    )) {
      return;
    }
    if (!context.mounted) return;
    try {
      final repository = await ref.read(repositoryProvider.future);
      await repository.deleteExchangeRate(rate);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(userError(error))));
      }
    }
  }
}

class _ExchangeRateEditor extends ConsumerStatefulWidget {
  const _ExchangeRateEditor({
    required this.reportingCurrency,
    required this.existing,
    this.rate,
  });

  final String reportingCurrency;
  final List<ExchangeRate> existing;
  final ExchangeRate? rate;

  @override
  ConsumerState<_ExchangeRateEditor> createState() =>
      _ExchangeRateEditorState();
}

class _ExchangeRateEditorState extends ConsumerState<_ExchangeRateEditor> {
  late String quote = widget.rate?.quote ?? widget.reportingCurrency;
  late String base =
      widget.rate?.base ??
      currencyDigits.keys.firstWhere((code) => code != quote);
  late DateTime date = widget.rate?.effectiveOn ?? DateTime.now();
  late final amount = TextEditingController(text: widget.rate?.rate);

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.rate != null;
    final currencies = {for (final code in currencyDigits.keys) code: code};
    return EditorFrame(
      title: editing ? 'Edit exchange rate' : 'Add exchange rate',
      action: 'Save exchange rate',
      fields: [
        if (editing)
          Text('$base/$quote · ${dateKey(date)}')
        else ...[
          ChoiceField(
            label: 'Base currency',
            value: base,
            options: currencies,
            onChanged: (value) {
              if (value != null) setState(() => base = value);
            },
          ),
          ChoiceField(
            label: 'Quote currency',
            value: quote,
            options: currencies,
            onChanged: (value) {
              if (value != null) setState(() => quote = value);
            },
          ),
          DateField(
            label: 'Effective date',
            value: date,
            lastDate: DateTime.now(),
            onChanged: (value) {
              if (value != null) setState(() => date = value);
            },
          ),
        ],
        TextField(
          controller: amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '$quote for 1 $base',
            suffixText: quote,
          ),
        ),
      ],
      onSave: () async {
        final rate = ExchangeRate(base, quote, date, amount.text);
        if (!editing && widget.existing.any((item) => item.id == rate.id)) {
          throw const FormatException(
            'This currency pair already has a rate for that date. Edit the saved rate.',
          );
        }
        final repository = await ref.read(repositoryProvider.future);
        await repository.saveExchangeRate(rate);
      },
    );
  }
}
