import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/finora_data.dart';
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
                    tooltip: context.tr('Previous month', 'الشهر السابق'),
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => setState(
                      () => month = DateTime(month.year, month.month - 1),
                    ),
                  ),
                  Text(
                    DateFormat.yMMMM(context.finoraDateLocale).format(month),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  IconButton(
                    tooltip: context.tr('Next month', 'الشهر التالي'),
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
                label: Text(context.tr('Set a limit', 'تعيين حد للإنفاق')),
              ),
            ],
          ),
        ),
        if (budgets.isEmpty)
          EmptyPanel(
            icon: Icons.donut_small_outlined,
            title: context.tr(
              'No budgets for this month',
              'لا توجد ميزانيات لهذا الشهر',
            ),
            detail: context.tr(
              'Set an overall spending limit or give a category its own budget.',
              'عيّن حدًا للإنفاق الإجمالي أو حدّد ميزانية لفئة معيّنة.',
            ),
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
    final spent = formatMinor(actual, budget.currency);
    final limit = formatMinor(budget.limit, budget.currency);
    final remaining = formatMinor(result.remaining.abs(), budget.currency);
    final status = result.remaining < 0
        ? context.tr('over budget', 'فوق الميزانية')
        : context.tr('remaining', 'متبقٍ');
    final utilization = (result.utilization * 100).toStringAsFixed(1);
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _categoryLabel(context, budget.category),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: onEdit,
                tooltip: context.tr('Edit budget', 'تعديل الميزانية'),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: context.tr('Delete budget', 'حذف الميزانية'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirmAction(
                    context,
                    context.tr(
                      'Delete this budget?',
                      'هل تريد حذف هذه الميزانية؟',
                    ),
                    context.tr(
                      'The spending limit for this month will be removed.',
                      'سيُحذف حد الإنفاق لهذا الشهر.',
                    ),
                    context.tr('Delete', 'حذف'),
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
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            context.tr(
                              userError(error),
                              'تعذّر حذف الميزانية. حاول مرة أخرى.',
                            ),
                          ),
                        ),
                      );
                    }
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              '$spent spent of $limit',
              'تم إنفاق $spent من أصل $limit',
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: result.utilization.clamp(0.0, 1.0),
            color: color,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            semanticsLabel: context.tr('Budget used', 'الميزانية المستخدمة'),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              '$remaining $status · $utilization% used',
              '$status $remaining · استُخدم $utilization٪',
            ),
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
  Widget build(BuildContext context) {
    final date = DateFormat.yMMM(context.finoraDateLocale).format(widget.month);
    return EditorFrame(
      title: context.tr('Spending limit · $date', 'حد الإنفاق · $date'),
      action: context.tr('Save budget', 'حفظ الميزانية'),
      fields: [
        ChoiceField<String>(
          label: context.tr('Budget category', 'فئة الميزانية'),
          value: category,
          options: {
            for (final item in [overallCategory, ...widget.snapshot.categories])
              item: _categoryLabel(context, item),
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
          label: context.tr('Monthly limit', 'الحد الشهري'),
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
}

String _categoryLabel(BuildContext context, String category) =>
    category == overallCategory
    ? context.tr(overallCategory, 'الإنفاق الإجمالي')
    : context.categoryLabel(category);
