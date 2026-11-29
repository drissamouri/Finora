import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/savings_projection.dart';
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
    final schedules = ref.watch(recurringProvider);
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
    return PageBody(
      children: [
        GlassPanel(
          emphasis: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Projected savings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text(
                'Estimates start next month and use scheduled income, expenses, subscriptions, and goal contributions.',
              ),
              const SizedBox(height: 12),
              schedules.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) =>
                    const Text('Could not load the savings projection.'),
                data: (state) {
                  final projection = projectSavings(snapshot, state, now);
                  String amount(int? value) => value == null
                      ? '—'
                      : formatMinor(value, snapshot.currency);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final point in projection)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Next ${point.months} ${point.months == 1 ? 'month' : 'months'}',
                          ),
                          subtitle: Text(
                            '${amount(point.saved)} saved before goal funding',
                          ),
                          trailing: Text('${amount(point.unspent)} unspent'),
                        ),
                      if (projection.any(
                        (point) => point.saved == null || point.unspent == null,
                      ))
                        const Text(
                          'A total is unavailable when a required exchange rate is missing or its amount is outside the supported range.',
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        CashFlowCard(snapshot: snapshot),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Planning tools',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ListTile(
                leading: const Icon(Icons.pie_chart_outline_rounded),
                title: const Text('Budgets'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/budgets'),
              ),
              ListTile(
                leading: const Icon(Icons.timeline_rounded),
                title: const Text('Financial planner'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/planner'),
              ),
            ],
          ),
        ),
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
      ],
    );
  }
}
