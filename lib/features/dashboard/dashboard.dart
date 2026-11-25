import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/currency_reporting.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/repository.dart';
import '../accounts/accounts.dart';
import '../budgets/budgets.dart';
import '../goals/goals.dart';
import '../transactions/transactions.dart';
import 'dashboard_plans.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final now = DateTime.now();
    final summary = snapshot.summary(now);
    final currency = snapshot.currency;
    final lastMonth = DateTime(now.year, now.month, 0);
    final report = snapshot.currencyReport(now);
    final balances = report.balances;
    final activity = report.activity;
    final (prior, _) = currencyBalances(
      snapshot.accounts,
      snapshot.entries,
      currency: currency,
      rates: snapshot.rates,
      through: lastMonth,
    );
    final budgets = snapshot.budgetsFor(now).toList();
    final overall = budgets
        .where((budget) => budget.category == overallCategory)
        .firstOrNull;
    final budgetRemaining = overall == null
        ? budgets.fold(
            0,
            (total, budget) =>
                total + budget.limit - budgetActual(budget, summary),
          )
        : overall.limit - summary.expenses;
    final recent = snapshot.entries.take(5);
    final goals = snapshot.goals.take(3);
    final theme = Theme.of(context);
    String amount(int? value) =>
        value == null ? '—' : formatMinor(value, currency);

    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '${DateFormat.yMMMM().format(now)}  ·  Combined in $currency',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (snapshot.accounts.isEmpty)
          EmptyPanel(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Make this ledger yours',
            detail: 'Add an account to see your balances and record your first transaction.',
            action: FilledButton.icon(
              onPressed: () => showAccountEditor(context, currency),
              icon: const Icon(Icons.add),
              label: const Text('Add an account'),
            ),
          ),
        GlassPanel(
          emphasis: true,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    color: theme.colorScheme.primary,
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  Text('Net worth', style: theme.textTheme.titleMedium),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                amount(balances?.netWorth),
                style: theme.textTheme.displaySmall,
              ),
              if (report.balanceIssue case final issue?)
                Text(issue, style: theme.textTheme.bodySmall),
              if (balances != null &&
                  prior != null &&
                  snapshot.entries.any(
                    (entry) => !entry.date.isAfter(lastMonth),
                  )) ...[
                const SizedBox(height: 7),
                Text(
                  '${balances.netWorth >= prior.netWorth ? '+' : ''}'
                  '${formatMinor(balances.netWorth - prior.netWorth, currency)} since last month',
                  style: TextStyle(
                    color: balances.netWorth >= prior.netWorth
                        ? positive(context)
                        : negative(context),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Wrap(
                spacing: 28,
                runSpacing: 12,
                children: [
                  _Value('Assets', amount(balances?.assets)),
                  _Value('Liabilities', amount(balances?.liabilities)),
                  _Value('Available cash', amount(balances?.cash)),
                  _Value('Account savings', amount(balances?.savings)),
                ],
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, box) {
            final values = [
              _Value(
                'Income',
                amount(activity?.income),
                color: positive(context),
                icon: Icons.south_west,
              ),
              _Value(
                'Expenses',
                amount(activity?.expenses),
                color: negative(context),
                icon: Icons.north_east,
              ),
              _Value(
                'Cash flow',
                amount(activity?.cashFlow),
                icon: Icons.swap_vert,
              ),
              _Value(
                'Savings rate',
                activity?.savingsRate == null
                    ? '—'
                    : '${(activity!.savingsRate! * 100).toStringAsFixed(1)}%',
                icon: Icons.savings_outlined,
              ),
            ];
            final columns = box.maxWidth >= 850
                ? 4
                : box.maxWidth >= 420
                ? 2
                : 1;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in values)
                  SizedBox(
                    width: (box.maxWidth - (columns - 1) * 12) / columns,
                    child: GlassPanel(
                      padding: const EdgeInsets.all(15),
                      child: item,
                    ),
                  ),
              ],
            );
          },
        ),
        LayoutBuilder(
          builder: (context, box) {
            final cash = CashFlowCard(snapshot: snapshot);
            final spend = SpendingCard(
              currency: currency,
              categories: activity?.byCategory ?? const {},
              issue: report.activityIssue,
            );
            return box.maxWidth < 760
                ? Column(children: [cash, const SizedBox(height: 16), spend])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: cash),
                      const SizedBox(width: 16),
                      Expanded(flex: 3, child: spend),
                    ],
                  );
          },
        ),
        if (budgets.isNotEmpty)
          GlassPanel(
            child: Row(
              children: [
                const Icon(Icons.donut_small_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: _Value(
                    'Budget remaining · $currency accounts',
                    formatMinor(budgetRemaining, currency),
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/budgets'),
                  child: const Text('Budgets'),
                ),
              ],
            ),
          ),
        if (snapshot.accounts.isNotEmpty &&
            (snapshot.preferences['showSafeToSpend'] != 'false' ||
                snapshot.preferences['showUpcoming'] != 'false'))
          DashboardPlans(snapshot: snapshot, summary: summary, today: now),
        if (goals.isNotEmpty && snapshot.preferences['showGoals'] != 'false')
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Savings goals',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/goals'),
                      child: const Text('View goals'),
                    ),
                  ],
                ),
                for (final goal in goals)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: GoalProgress(
                      goal: goal,
                      onTap: () => showGoalDetails(context, goal.id),
                    ),
                  ),
              ],
            ),
          ),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent transactions',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go('/transactions'),
                    child: const Text('View all'),
                  ),
                ],
              ),
              if (recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No transactions yet.',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                )
              else
                for (final entry in recent)
                  EntryTile(entry: entry, snapshot: snapshot),
            ],
          ),
        ),
      ],
    );
  }
}

class _Value extends StatelessWidget {
  const _Value(this.label, this.amount, {this.color, this.icon});
  final String label, amount;
  final Color? color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, color: color ?? theme.colorScheme.primary, size: 18),
          const SizedBox(height: 5),
        ],
        Text(
          label,
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 3),
        Text(amount, style: theme.textTheme.titleLarge?.copyWith(color: color)),
      ],
    );
  }
}

enum _ChartMode {
  flow('Net cash flow'),
  income('Income'),
  expenses('Expenses'),
  balance('Cash balance');

  const _ChartMode(this.label);
  final String label;
}

class CashFlowCard extends StatefulWidget {
  const CashFlowCard({super.key, required this.snapshot});
  final LedgerSnapshot snapshot;
  @override
  State<CashFlowCard> createState() => _CashFlowCardState();
}

class _CashFlowCardState extends State<CashFlowCard> {
  int? days = 30;
  DateTimeRange? customDates;
  _ChartMode mode = _ChartMode.flow;

  int _ordinal(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      86400000;

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    final currency = snapshot.currency;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final start = days == null && customDates != null
        ? customDates!.start
        : DateTime(now.year, now.month, now.day - (days ?? 30) + 1);
    final end = days == null && customDates != null ? customDates!.end : now;
    final firstDay = _ordinal(start);
    final span = _ordinal(end) - firstDay + 1;
    final step = math.max(1, (span / 32).ceil());
    final bucketCount = (span / step).ceil();
    DateTime startFor(int index) =>
        DateTime(start.year, start.month, start.day + index * step);
    DateTime endFor(int index) => DateTime(
      start.year,
      start.month,
      start.day + math.min(span - 1, (index + 1) * step - 1),
    );
    final values = <int>[];
    final rates = snapshot.rates;
    final cashAccounts = snapshot.accounts.where(
      (account) => account.kind.isCash,
    );
    final buckets = List.generate(bucketCount, (_) => <Entry>[]);
    var hasActivity = false;
    if (mode != _ChartMode.balance) {
      for (final entry in snapshot.entries) {
        final offset = _ordinal(entry.date) - firstDay;
        if (offset < 0 || offset >= span) continue;
        buckets[offset ~/ step].add(entry);
        hasActivity = true;
      }
    }
    final visible = mode == _ChartMode.balance
        ? cashAccounts.isNotEmpty
        : hasActivity;
    int activityValue(CurrencyActivity activity) => switch (mode) {
      _ChartMode.flow => activity.cashFlow,
      _ChartMode.income => activity.income,
      _ChartMode.expenses => activity.expenses,
      _ChartMode.balance => 0,
    };
    String? issue;
    var total = 0;
    if (visible && mode != _ChartMode.balance) {
      final (activity, problem) = currencyActivity(
        snapshot.accounts,
        buckets.expand((entries) => entries),
        currency: currency,
        rates: rates,
        start: start,
        through: end,
      );
      issue = problem;
      if (activity != null) total = activityValue(activity);
    }
    for (
      var index = 0;
      visible && issue == null && index < bucketCount;
      index++
    ) {
      if (mode == _ChartMode.balance) {
        final (balances, problem) = currencyBalances(
          cashAccounts,
          snapshot.entries,
          currency: currency,
          rates: rates,
          through: endFor(index),
        );
        issue = problem;
        if (balances != null) {
          values.add(balances.cash);
          total = balances.cash;
        }
      } else {
        final (activity, problem) = currencyActivity(
          snapshot.accounts,
          buckets[index],
          currency: currency,
          rates: rates,
          start: startFor(index),
          through: endFor(index),
        );
        issue = problem;
        if (activity != null) values.add(activityValue(activity));
      }
    }
    final divisor = math.pow(10, currencyDigits[currency] ?? 2);
    final spots = [
      for (final (index, value) in values.indexed)
        FlSpot(index.toDouble(), value / divisor),
    ];
    final axis = math.max(1, (values.length / 4).ceil()).toDouble();
    final dateLabel = DateFormat.MMMd();

    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cash flow', style: theme.textTheme.titleLarge),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<_ChartMode>(
                value: mode,
                onChanged: (value) {
                  if (value != null) setState(() => mode = value);
                },
                items: [
                  for (final item in _ChartMode.values)
                    DropdownMenuItem(value: item, child: Text(item.label)),
                ],
              ),
              DropdownButton<int>(
                value: days ?? 0,
                onChanged: (value) async {
                  if (value == null) return;
                  if (value != 0) {
                    setState(() => days = value);
                    return;
                  }
                  final range = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(1900),
                    lastDate: now,
                    initialDateRange: customDates,
                  );
                  if (mounted && range != null) {
                    setState(() {
                      customDates = range;
                      days = null;
                    });
                  }
                },
                items: [
                  for (final (number, label) in [
                    (7, '7 days'),
                    (30, '30 days'),
                    (90, '90 days'),
                    (182, '6 months'),
                    (365, '12 months'),
                    (0, 'Custom'),
                  ])
                    DropdownMenuItem(value: number, child: Text(label)),
                ],
              ),
            ],
          ),
          Text(
            '${dateLabel.format(start)} – ${DateFormat.yMMMd().format(end)} · Combined in $currency',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          if (issue != null)
            Text(issue, style: theme.textTheme.bodyMedium)
          else if (!visible)
            const SizedBox(
              height: 145,
              child: Center(child: Text('No activity in this date range.')),
            )
          else ...[
            Text(
              formatMinor(total, currency),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Semantics(
              label:
                  '${mode.label} chart in $currency. ${formatMinor(total, currency)}.',
              child: SizedBox(
                height: 177,
                child: LineChart(
                  duration: motion(context),
                  LineChartData(
                    minX: 0,
                    maxX: math.max(1, values.length - 1).toDouble(),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: false,
                        color: scheme.primary,
                        barWidth: 2.4,
                        dotData: FlDotData(show: spots.length == 1),
                        belowBarData: BarAreaData(
                          show: true,
                          color: scheme.primary.withValues(alpha: .15),
                        ),
                      ),
                    ],
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (_) =>
                          FlLine(color: scheme.outline.withValues(alpha: .22)),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 42,
                          getTitlesWidget: (value, _) => Text(
                            NumberFormat.compact().format(value),
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: axis,
                          reservedSize: 28,
                          getTitlesWidget: (value, _) =>
                              value.toInt() >= values.length
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    dateLabel.format(startFor(value.toInt())),
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipColor: (_) => scheme.inverseSurface,
                        getTooltipItems: (spots) => [
                          for (final spot in spots)
                            LineTooltipItem(
                              '${dateLabel.format(startFor(spot.x.toInt()))}'
                              '${step == 1 || startFor(spot.x.toInt()) == endFor(spot.x.toInt()) ? '' : ' – ${dateLabel.format(endFor(spot.x.toInt()))}'}\n'
                              '${formatMinor(values[spot.x.toInt()], currency)}',
                              TextStyle(color: scheme.onInverseSurface),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class SpendingCard extends StatelessWidget {
  const SpendingCard({
    super.key,
    required this.currency,
    required this.categories,
    this.issue,
  });
  final String currency;
  final Map<String, int> categories;
  final String? issue;
  static const colors = [
    Color(0xFFAA9DFF),
    Color(0xFF71D6BA),
    Color(0xFF76B4FF),
    Color(0xFFF0AD92),
    Color(0xFFDC8FC0),
    Color(0xFFF0C977),
  ];
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = categories.entries.where((row) => row.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = list.fold(0, (sum, item) => sum + item.value);
    final visible = [
      ...list.take(5),
      if (list.length > 5)
        MapEntry(
          'Other categories',
          list.skip(5).fold(0, (sum, item) => sum + item.value),
        ),
    ];

    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Spending by category', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (issue != null)
            Text(issue!, style: theme.textTheme.bodyMedium)
          else if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('Category totals appear after you record spending.'),
            )
          else ...[
            SizedBox(
              height: 118,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ExcludeSemantics(
                    child: PieChart(
                      duration: motion(context),
                      PieChartData(
                        centerSpaceRadius: 42,
                        sectionsSpace: 3,
                        sections: [
                          for (final (index, item) in visible.indexed)
                            PieChartSectionData(
                              value: item.value.toDouble(),
                              color: colors[index],
                              showTitle: false,
                              radius: 13,
                            ),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    '${visible.length} groups',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            for (final (index, item) in visible.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.circle, size: 9, color: colors[index]),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(item.key, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${formatMinor(item.value, currency)} · ${(item.value * 100 / total).toStringAsFixed(0)}%',
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
