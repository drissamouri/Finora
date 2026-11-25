import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/repository.dart';

int budgetActual(LedgerBudget budget, LedgerSummary summary) =>
    budget.category == overallCategory
    ? summary.expenses
    : summary.byCategory[budget.category] ?? 0;

class BudgetsPage extends ConsumerStatefulWidget {
  const BudgetsPage({super.key});
  @override
  ConsumerState<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends ConsumerState<BudgetsPage> {
  DateTime month = monthOnly(DateTime.now());
  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final summary = LedgerSummary.calculate(
      snapshot.accounts,
      snapshot.entries,
      currency: snapshot.currency,
      month: month,
      through: DateTime.now(),
    );
    final budgets = snapshot.budgetsFor(month).toList();
    void edit([LedgerBudget? budget]) => showEditor<bool>(
      context,
      BudgetEditor(snapshot: snapshot, month: month, budget: budget),
    );
    return PageBody(
      children: [
        GlassPanel(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => setState(
                      () => month = DateTime(month.year, month.month - 1),
                    ),
                  ),
                  Text(
                    DateFormat.yMMMM().format(month),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => setState(
                      () => month = DateTime(month.year, month.month + 1),
                    ),
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: edit,
                icon: const Icon(Icons.add),
                label: const Text('Set a limit'),
              ),
            ],
          ),
        ),
        if (budgets.isEmpty)
          const EmptyPanel(
            icon: Icons.donut_small_outlined,
            title: 'No budgets for this month',
            detail: 'Set an overall spending limit or give a category its own budget.',
          )
        else
          for (final budget in budgets)
            _BudgetCard(
              budget: budget,
              actual: budgetActual(budget, summary),
              onEdit: () => edit(budget),
            ),
      ],
    );
  }
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({
    required this.budget,
    required this.actual,
    required this.onEdit,
  });
  final LedgerBudget budget;
  final int actual;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = BudgetResult(budget.limit, actual);
    final color = result.remaining < 0
        ? negative(context)
        : Theme.of(context).colorScheme.primary;
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  budget.category,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: onEdit,
                tooltip: 'Edit budget',
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete budget',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirmAction(
                    context,
                    'Delete this budget?',
                    'The spending limit for this month will be removed.',
                    'Delete',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  try {
                    final repository = await ref.read(
                      repositoryProvider.future,
                    );
                    await repository.deleteBudget(budget);
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(userError(error))));
                    }
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${formatMinor(actual, budget.currency)} spent of ${formatMinor(budget.limit, budget.currency)}',
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: result.utilization.clamp(0.0, 1.0),
            color: color,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            semanticsLabel: 'Budget used',
          ),
          const SizedBox(height: 8),
          Text(
            '${formatMinor(result.remaining.abs(), budget.currency)} ${result.remaining < 0 ? 'over budget' : 'remaining'}'
            ' · ${(result.utilization * 100).toStringAsFixed(1)}% used',
            style: TextStyle(color: color),
          ),
        ],
      ),
    );
  }
}

class BudgetEditor extends ConsumerStatefulWidget {
  const BudgetEditor({
    super.key,
    required this.snapshot,
    required this.month,
    this.budget,
  });
  final LedgerSnapshot snapshot;
  final DateTime month;
  final LedgerBudget? budget;
  @override
  ConsumerState<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends ConsumerState<BudgetEditor> {
  late final amount = TextEditingController(
    text: widget.budget == null
        ? ''
        : editMinor(widget.budget!.limit, widget.budget!.currency),
  );
  late String category = widget.budget?.category ?? overallCategory;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Spending limit · ${DateFormat.yMMM().format(widget.month)}',
    action: 'Save budget',
    fields: [
      ChoiceField<String>(
        label: 'Budget category',
        value: category,
        options: {
          for (final item in [overallCategory, ...widget.snapshot.categories])
            item: item,
        },
        onChanged: widget.budget != null
            ? null
            : (value) {
                if (value != null) setState(() => category = value);
              },
      ),
      AmountField(
        controller: amount,
        currency: widget.snapshot.currency,
        label: 'Monthly limit',
      ),
    ],
    onSave: () async {
      final repository = await ref.read(repositoryProvider.future);
      await repository.saveBudget(
        widget.snapshot.currency,
        category,
        widget.month,
        parseMinor(amount.text, widget.snapshot.currency),
      );
    },
  );
}
