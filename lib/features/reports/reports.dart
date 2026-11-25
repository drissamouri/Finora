import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../budgets/budgets.dart';
import '../dashboard/dashboard.dart';

class AnalyticsPage extends ConsumerWidget {
  const AnalyticsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final now = DateTime.now();
    final summary = snapshot.summary(now);
    final month = DateFormat.yMMMM().format(now);
    final report = snapshot.currencyReport(now);
    final activity = report.activity;
    final previous = snapshot
        .currencyReport(DateTime(now.year, now.month, 0))
        .activity;
    final merchants = activity?.byDescription ?? const <String, int>{};
    final top = merchants.entries.where((item) => item.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final savingsRate = activity?.savingsRate;
    final trackedBudgets = snapshot.budgetsFor(now).toList();
    final withinBudget = trackedBudgets
        .where((budget) => budgetActual(budget, summary) <= budget.limit)
        .length;

    return PageBody(
      children: [
        CashFlowCard(snapshot: snapshot),
        SpendingCard(
          currency: snapshot.currency,
          categories: activity?.byCategory ?? const {},
          issue: report.activityIssue,
        ),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Financial health · $month',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text('Combined in ${snapshot.currency}'),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Savings rate'),
                subtitle: const Text(
                  'Net cash flow divided by recorded income',
                ),
                trailing: Text(
                  savingsRate == null
                      ? '—'
                      : '${(savingsRate * 100).toStringAsFixed(1)}%',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Expense-to-income ratio'),
                subtitle: const Text(
                  'Recorded spending divided by recorded income',
                ),
                trailing: Text(
                  activity == null || activity.income == 0
                      ? '—'
                      : '${(activity.expenses * 100 / activity.income).toStringAsFixed(1)}%',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Budget adherence'),
                subtitle: Text('Limits met for ${snapshot.currency} accounts'),
                trailing: Text(
                  trackedBudgets.isEmpty
                      ? '—'
                      : '$withinBudget / ${trackedBudgets.length}',
                ),
              ),
              if (activity != null && previous != null && previous.expenses > 0)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Spending compared with last month'),
                  subtitle: const Text(
                    'This month to date compared with the full previous month',
                  ),
                  trailing: Text(
                    '${((activity.expenses - previous.expenses) * 100 / previous.expenses).toStringAsFixed(1)}%',
                  ),
                ),
            ],
          ),
        ),
        if (top.isNotEmpty)
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Spending by description',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final item in top.take(8))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.key),
                    trailing: Text(formatMinor(item.value, snapshot.currency)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});
  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  DateTime month = monthOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final end = DateTime(month.year, month.month + 1, 0);
    final now = DateTime.now();
    final through = end.isAfter(now) ? now : end;
    final summary = snapshot.summary(through);
    final report = snapshot.currencyReport(through);
    final balances = report.balances;
    final activity = report.activity;
    final rows = [
      ('Income', activity?.income),
      ('Spending net of refunds', activity?.expenses),
      ('Net cash flow', activity?.cashFlow),
      ('Assets', balances?.assets),
      ('Liabilities', balances?.liabilities),
      ('Net worth', balances?.netWorth),
    ];
    final budgets = snapshot.budgetsFor(month).toList();
    final theme = Theme.of(context);

    Future<void> export() async {
      if (!await confirmAction(
        context,
        'Export unencrypted report?',
        'The CSV contains financial totals in readable text.',
        'Export',
      )) {
        return;
      }
      if (!context.mounted) return;
      try {
        final csv = [
          'Metric,Amount,Currency,Period',
          for (final (label, amount) in rows)
            '$label,${editMinor(amount!, snapshot.currency)},${snapshot.currency},${monthKey(month)}',
        ].join('\r\n');
        final uri = await FilePicker.saveFile(
          fileName: 'glassledger-report-${monthKey(month)}.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
        );
        if (uri != null && context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Report saved.')));
        }
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(userError(error))));
        }
      }
    }

    return PageBody(
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => setState(
                      () => month = DateTime(month.year, month.month - 1),
                    ),
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      DateFormat.yMMMM().format(month),
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    onPressed: month == monthOnly(now)
                        ? null
                        : () => setState(
                            () => month = DateTime(month.year, month.month + 1),
                          ),
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Center(child: Text('Combined in ${snapshot.currency}')),
              for (final (label, amount) in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  trailing: Text(
                    amount == null
                        ? '—'
                        : formatMinor(amount, snapshot.currency),
                  ),
                ),
              if (report.balanceIssue case final issue?)
                Text(issue, style: theme.textTheme.bodyMedium),
              if (report.activityIssue case final issue?)
                Text(issue, style: theme.textTheme.bodyMedium),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: balances == null || activity == null
                      ? null
                      : export,
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Export report CSV'),
                ),
              ),
            ],
          ),
        ),
        SpendingCard(
          currency: snapshot.currency,
          categories: activity?.byCategory ?? const {},
          issue: report.activityIssue,
        ),
        if (budgets.isNotEmpty)
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Budget performance · ${snapshot.currency} accounts',
                  style: theme.textTheme.titleLarge,
                ),
                for (final budget in budgets)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(budget.category),
                    subtitle: Text(
                      '${formatMinor(budgetActual(budget, summary), snapshot.currency)} spent',
                    ),
                    trailing: Text(
                      '${formatMinor(BudgetResult(budget.limit, budgetActual(budget, summary)).remaining, snapshot.currency)} left',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
