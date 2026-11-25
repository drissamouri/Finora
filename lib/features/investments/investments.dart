import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/database.dart';
import '../../core/investment_repository.dart';
import '../../core/money.dart';

final _investments = FutureProvider(
  (ref) async =>
      InvestmentRepository((await ref.watch(repositoryProvider.future)).db),
);
final _portfolio = StreamProvider((ref) async* {
  yield* (await ref.watch(_investments.future)).watch();
});

class InvestmentsPage extends ConsumerWidget {
  const InvestmentsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    final portfolio = ref.watch(_portfolio);
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    void add() => showEditor<bool>(
      context,
      _InvestmentEditor(currency: snapshot.currency),
    );
    return portfolio.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load investments.')),
      data: (items) {
        final latest = items
            .where(
              (item) =>
                  item.holding.currency == snapshot.currency &&
                  item.latest != null,
            )
            .toList();
        final value = latest.fold(
          0,
          (total, item) => total + item.latest!.minor,
        );
        final gain = latest.fold(0, (total, item) => total + item.gain!);
        return PageBody(
          children: [
            if (items.isEmpty)
              EmptyPanel(
                icon: Icons.show_chart,
                title: 'Add an investment holding',
                detail: 'Record purchases and enter valuations when you have updated figures.',
                action: FilledButton.icon(
                  onPressed: add,
                  icon: const Icon(Icons.add),
                  label: const Text('Add holding'),
                ),
              )
            else ...[
              GlassPanel(
                emphasis: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Manual portfolio · ${snapshot.currency}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      latest.isEmpty
                          ? 'No valuations'
                          : formatMinor(value, snapshot.currency),
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    if (latest.isNotEmpty)
                      Text(
                        '${formatMinor(gain, snapshot.currency)} unrealized gain or loss',
                        style: TextStyle(
                          color: gain >= 0
                              ? positive(context)
                              : negative(context),
                        ),
                      ),
                    const SizedBox(height: 8),
                    const Text(
                      'Portfolio valuations are tracked separately from ledger account balances.',
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: add,
                        icon: const Icon(Icons.add),
                        label: const Text('Add holding'),
                      ),
                    ),
                  ],
                ),
              ),
              for (final item in items)
                GlassPanel(
                  padding: const EdgeInsets.all(8),
                  child: ListTile(
                    leading: const Icon(Icons.show_chart),
                    title: Text(item.holding.name),
                    subtitle: Text(
                      '${item.holding.quantity} units · ${HoldingKind.values.byName(item.holding.kind).label}',
                    ),
                    trailing: Text(
                      item.latest == null
                          ? 'Unvalued'
                          : formatMinor(
                              item.latest!.minor,
                              item.holding.currency,
                            ),
                    ),
                    onTap: () => _showInvestment(context, item.holding.id),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

void _showInvestment(BuildContext parent, String id) {
  showEditor<void>(
    parent,
    Consumer(
      builder: (context, ref, _) {
        final item = ref
            .watch(_portfolio)
            .value
            ?.where((item) => item.holding.id == id)
            .firstOrNull;
        if (item == null) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Holding unavailable.'),
          );
        }
        final holding = item.holding;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      holding.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text('${holding.quantity} units · ${holding.currency}'),
              Text(
                'Purchase cost · ${formatMinor(holding.cost, holding.currency)}',
              ),
              Text('Fees · ${formatMinor(holding.fees, holding.currency)}'),
              Text(
                'Purchased · ${DateFormat.yMMMd().format(DateTime.parse(holding.purchasedOn))}',
              ),
              const SizedBox(height: 10),
              Wrap(
                runSpacing: 8,
                spacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () => showEditor<bool>(
                      context,
                      _ValuationEditor(holding: holding),
                    ),
                    child: const Text('Record valuation'),
                  ),
                  OutlinedButton(
                    onPressed: () => showEditor<bool>(
                      context,
                      _InvestmentEditor(
                        currency: holding.currency,
                        holding: holding,
                      ),
                    ),
                    child: const Text('Edit holding'),
                  ),
                ],
              ),
              if (item.history.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Valuation history',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final valuation in item.history)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      DateFormat.yMMMd().format(
                        DateTime.parse(valuation.assessedOn),
                      ),
                    ),
                    trailing: Text(
                      formatMinor(valuation.minor, holding.currency),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );
}

class _InvestmentEditor extends ConsumerStatefulWidget {
  const _InvestmentEditor({required this.currency, this.holding});
  final String currency;
  final HoldingRow? holding;
  @override
  ConsumerState<_InvestmentEditor> createState() => _InvestmentEditorState();
}

class _InvestmentEditorState extends ConsumerState<_InvestmentEditor> {
  late final name = TextEditingController(text: widget.holding?.name);
  late final quantity = TextEditingController(text: widget.holding?.quantity);
  late final cost = TextEditingController(
    text: editMinor(widget.holding?.cost ?? 0, widget.currency),
  );
  late final fees = TextEditingController(
    text: editMinor(widget.holding?.fees ?? 0, widget.currency),
  );
  late String currency = widget.currency;
  late HoldingKind kind = widget.holding == null
      ? HoldingKind.stock
      : HoldingKind.values.byName(widget.holding!.kind);
  late DateTime date = widget.holding == null
      ? DateTime.now()
      : DateTime.parse(widget.holding!.purchasedOn);

  @override
  void dispose() {
    for (final field in [name, quantity, cost, fees]) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.holding == null
        ? 'New investment holding'
        : 'Edit investment holding',
    action: 'Save holding',
    fields: [
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Name or ticker'),
      ),
      ChoiceField(
        label: 'Asset type',
        value: kind,
        options: {for (final item in HoldingKind.values) item: item.label},
        onChanged: (value) {
          if (value != null) setState(() => kind = value);
        },
      ),
      if (widget.holding == null)
        CurrencyField(
          value: currency,
          onChanged: (value) => setState(() => currency = value),
        ),
      TextField(
        controller: quantity,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Quantity'),
      ),
      AmountField(
        controller: cost,
        currency: currency,
        label: 'Total purchase amount',
      ),
      AmountField(controller: fees, currency: currency, label: 'Fees'),
      DateField(
        label: 'Purchase date',
        value: date,
        lastDate: DateTime.now(),
        onChanged: (value) {
          if (value != null) setState(() => date = value);
        },
      ),
    ],
    onSave: () async {
      final repository = await ref.read(_investments.future);
      await repository.saveHolding(
        name.text,
        kind,
        currency,
        quantity.text,
        parseMinor(cost.text, currency),
        parseMinor(fees.text, currency),
        date,
        id: widget.holding?.id,
      );
    },
  );
}

class _ValuationEditor extends ConsumerStatefulWidget {
  const _ValuationEditor({required this.holding});
  final HoldingRow holding;
  @override
  ConsumerState<_ValuationEditor> createState() => _ValuationEditorState();
}

class _ValuationEditorState extends ConsumerState<_ValuationEditor> {
  final value = TextEditingController();
  DateTime date = DateTime.now();
  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Record manual valuation',
    action: 'Save valuation',
    fields: [
      AmountField(
        controller: value,
        currency: widget.holding.currency,
        label: 'Total holding value',
      ),
      DateField(
        label: 'Valuation date',
        value: date,
        lastDate: DateTime.now(),
        onChanged: (value) {
          if (value != null) setState(() => date = value);
        },
      ),
    ],
    onSave: () async {
      final repository = await ref.read(_investments.future);
      await repository.saveValuation(
        widget.holding.id,
        parseMinor(value.text, widget.holding.currency),
        date,
      );
    },
  );
}
