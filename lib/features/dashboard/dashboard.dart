import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/currency_reporting.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/repository.dart';
import '../accounts/accounts.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final now = DateTime.now();
    final report = snapshot.currencyReport(now);
    final theme = Theme.of(context);
    String amount(int? value) =>
        value == null ? '—' : formatMinor(value, snapshot.currency);

    return LayoutBuilder(
      builder: (context, size) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: (size.maxWidth - 32).clamp(120.0, 580.0),
              child: GlassPanel(
                emphasis: true,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Net worth', style: theme.textTheme.titleMedium),
                    Text(
                      amount(report.balances?.netWorth),
                      style: theme.textTheme.displaySmall,
                    ),
                    if (report.balanceIssue case final issue?)
                      Text(issue, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 24),
                    Text(
                      DateFormat.yMMMM().format(now),
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (label, value) in [
                          ('Income', report.activity?.income),
                          ('Expenses', report.activity?.expenses),
                        ])
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label),
                                Text(
                                  amount(value),
                                  style: theme.textTheme.titleMedium,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (report.activityIssue case final issue?)
                      Text(issue, style: theme.textTheme.bodySmall),
                    if (snapshot.accounts.isEmpty) ...[
                      const SizedBox(height: 18),
                      FilledButton.tonalIcon(
                        onPressed: () =>
                            showAccountEditor(context, snapshot.currency),
                        icon: const Icon(Icons.add),
                        label: const Text('Add an account'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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
