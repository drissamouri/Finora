import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/planning.dart';
import '../../core/repository.dart';

class PlannerPage extends ConsumerWidget {
  const PlannerPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ForecastEditor(key: ValueKey(snapshot.currency), snapshot: snapshot);
  }
}

enum _Scenario {
  conservative('Conservative'),
  expected('Expected'),
  optimistic('Optimistic'),
  custom('Custom');

  const _Scenario(this.label);
  final String label;
}

class ForecastEditor extends ConsumerStatefulWidget {
  const ForecastEditor({super.key, required this.snapshot});
  final LedgerSnapshot snapshot;
  @override
  ConsumerState<ForecastEditor> createState() => _ForecastEditorState();
}

class _ForecastEditorState extends ConsumerState<ForecastEditor> {
  final income = TextEditingController(),
      expense = TextEditingController(),
      allocation = TextEditingController(),
      principal = TextEditingController(),
      growth = TextEditingController(),
      inflation = TextEditingController(),
      oneTime = TextEditingController(),
      movementMonth = TextEditingController(),
      horizon = TextEditingController();
  late final controllers = [
    income,
    expense,
    allocation,
    principal,
    growth,
    inflation,
    oneTime,
    movementMonth,
    horizon,
  ];
  _Scenario scenario = _Scenario.expected;
  String? error;
  int historicMonths = 0;

  String get currency => widget.snapshot.currency;
  String get preferenceKey => 'forecast.custom.$currency';

  @override
  void initState() {
    super.initState();
    _load(_Scenario.expected);
  }

  @override
  void dispose() {
    for (final controller in controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _load(_Scenario value) {
    final now = DateTime.now();
    final accounts = widget.snapshot.accounts
        .where((item) => item.currency == currency)
        .map((item) => item.id)
        .toSet();
    final history = <LedgerSummary>[];
    for (var offset = 1; offset <= 3; offset++) {
      final start = DateTime(now.year, now.month - offset);
      final end = DateTime(now.year, now.month - offset + 1);
      if (widget.snapshot.entries.any(
        (entry) =>
            accounts.contains(entry.accountId) &&
            !entry.date.isBefore(start) &&
            entry.date.isBefore(end) &&
            (entry.kind == EntryKind.income || entry.kind.affectsSpending),
      )) {
        history.add(widget.snapshot.summary(DateTime(end.year, end.month, 0)));
      }
    }
    historicMonths = history.length;
    int average(int Function(LedgerSummary) read) => history.isEmpty
        ? 0
        : roundedRatio(
            history.fold(0, (sum, period) => sum + read(period)),
            1,
            history.length,
          );
    final expectedIncome = average((period) => period.income);
    final expectedExpense = math.max(0, average((period) => period.expenses));
    final (
      incomeFactor,
      expenseFactor,
      growthBps,
      inflationBps,
    ) = switch (value) {
      _Scenario.conservative => (90, 110, 0, 450),
      _Scenario.optimistic => (105, 95, 300, 200),
      _ => (100, 100, 100, 300),
    };
    final values = [
      editMinor(roundedRatio(expectedIncome, incomeFactor, 100), currency),
      editMinor(roundedRatio(expectedExpense, expenseFactor, 100), currency),
      '0',
      '0',
      '${growthBps / 100}',
      '${inflationBps / 100}',
      '0',
      '1',
      '12',
    ];
    final data = widget.snapshot.preferences[preferenceKey];
    if (value == _Scenario.custom && data != null) {
      try {
        final custom = (jsonDecode(data) as List<dynamic>).cast<String>();
        if (custom.length == values.length) values.setAll(0, custom);
      } on FormatException {
        // The default assumptions remain editable if a preference is malformed.
      } on TypeError {
        // The default assumptions remain editable if a preference is malformed.
      }
    }
    for (final (index, controller) in controllers.indexed) {
      controller.text = values[index];
    }
  }

  ForecastInput _input(LedgerSummary summary) {
    final months = int.tryParse(horizon.text);
    final moveAt = int.tryParse(movementMonth.text);
    if (months == null ||
        months < 1 ||
        months > 120 ||
        moveAt == null ||
        moveAt < 1 ||
        moveAt > 120) {
      throw const FormatException(
        'Enter a horizon and one-time month between 1 and 120.',
      );
    }
    int amount(TextEditingController controller, {bool signed = false}) {
      final value = parseMinor(controller.text, currency);
      if (!signed && value < 0) {
        throw const FormatException('Monthly amounts must be zero or greater.');
      }
      return value;
    }

    int percent(TextEditingController controller) {
      final value = parseMinor(controller.text, 'USD');
      if (value < -5000 || value > 5000) {
        throw const FormatException('Use annual rates between −50% and 50%.');
      }
      return value;
    }

    return ForecastInput(
      cash: summary.cash,
      netWorth: summary.netWorth,
      debt: summary.liabilities,
      income: amount(income),
      expenses: amount(expense),
      monthlyAllocation: amount(allocation),
      principal: amount(principal),
      salaryGrowthBps: percent(growth),
      inflationBps: percent(inflation),
      oneTime: amount(oneTime, signed: true),
      oneTimeMonth: moveAt,
      months: months,
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.snapshot.summary(DateTime.now());
    final theme = Theme.of(context);
    void changed() => setState(() => error = null);
    Widget rateField(String label, TextEditingController controller) =>
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(labelText: label, suffixText: '%'),
        );
    Widget numberField(String label, TextEditingController controller) =>
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label),
        );
    return PageBody(
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('What-if forecast', style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                historicMonths == 0
                    ? 'Enter your monthly assumptions to start a hypothetical projection.'
                    : 'Presets use your last $historicMonths closed month(s) with income or spending. Edit the assumptions to explore changes.',
              ),
              const SizedBox(height: 12),
              ChoiceField(
                label: 'Scenario',
                value: scenario,
                options: {
                  for (final item in _Scenario.values) item: item.label,
                },
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      scenario = value;
                      _load(value);
                      error = null;
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: Listenable.merge(controllers),
                builder: (context, _) => Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  children: [
                    for (final months in [1, 3, 6, 12, 24, 60])
                      ChoiceChip(
                        label: Text(
                          months < 12 ? '$months mo' : '${months ~/ 12} yr',
                        ),
                        selected: horizon.text == months.toString(),
                        onSelected: (_) {
                          horizon.text = months.toString();
                          changed();
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, box) {
                  final twoColumns = box.maxWidth >= 550;
                  final fields = [
                    AmountField(
                      controller: income,
                      currency: currency,
                      label: 'Monthly income',
                    ),
                    AmountField(
                      controller: expense,
                      currency: currency,
                      label: 'Monthly expenses',
                    ),
                    AmountField(
                      controller: allocation,
                      currency: currency,
                      label: 'Monthly goal allocation',
                    ),
                    AmountField(
                      controller: principal,
                      currency: currency,
                      label: 'Monthly principal payment',
                    ),
                    rateField('Annual income growth', growth),
                    rateField('Annual expense inflation', inflation),
                    AmountField(
                      controller: oneTime,
                      currency: currency,
                      label: 'One-time income or purchase',
                      signed: true,
                    ),
                    numberField('One-time event month', movementMonth),
                    numberField('Projection months', horizon),
                  ];
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final field in fields)
                        SizedBox(
                          width: twoColumns
                              ? (box.maxWidth - 12) / 2
                              : box.maxWidth,
                          child: field,
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              const Text(
                'Rates are prorated monthly. Goal allocations are virtual. Include debt interest in expenses and enter principal separately.',
              ),
              const SizedBox(height: 10),
              if (error != null)
                Text(error!, style: TextStyle(color: negative(context))),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save as custom scenario'),
                  onPressed: () async {
                    try {
                      _input(summary);
                      final repository = await ref.read(
                        repositoryProvider.future,
                      );
                      await repository.savePreference(
                        preferenceKey,
                        jsonEncode([for (final item in controllers) item.text]),
                      );
                      if (mounted) setState(() => scenario = _Scenario.custom);
                    } catch (exception) {
                      if (mounted) setState(() => error = userError(exception));
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge(controllers),
          builder: (context, _) {
            try {
              final points = _input(summary).project();
              return ForecastResults(points: points, currency: currency);
            } on FormatException catch (exception) {
              return GlassPanel(
                child: Text(
                  exception.message,
                  style: TextStyle(color: negative(context)),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}

class ForecastResults extends StatelessWidget {
  const ForecastResults({
    super.key,
    required this.points,
    required this.currency,
  });
  final List<ForecastPoint> points;
  final String currency;
  @override
  Widget build(BuildContext context) {
    final last = points.last;
    final scheme = Theme.of(context).colorScheme;
    final divisor = math.pow(10, currencyDigits[currency] ?? 2);
    return GlassPanel(
      emphasis: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Projected after ${last.month} month${last.month == 1 ? '' : 's'}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 10,
            children: [
              for (final (label, value) in [
                ('Cash balance', last.cash),
                ('Net worth', last.netWorth),
                ('Debt balance', last.debt),
                ('Goal allocations', last.allocated),
                ('Income in final month', last.income),
                ('Expenses in final month', last.expenses),
              ])
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label),
                    Text(
                      formatMinor(value, currency),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Projected cash balance · $currency'),
          const SizedBox(height: 14),
          Semantics(
            label:
                'Projected cash balance in $currency. ${formatMinor(last.cash, currency)} at month ${last.month}.',
            child: SizedBox(
              height: 165,
              child: LineChart(
                duration: motion(context),
                LineChartData(
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (final point in points)
                          FlSpot(point.month.toDouble(), point.cash / divisor),
                      ],
                      color: scheme.primary,
                      barWidth: 2.5,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: scheme.primary.withValues(alpha: .14),
                      ),
                    ),
                  ],
                  titlesData: const FlTitlesData(
                    topTitles: AxisTitles(),
                    rightTitles: AxisTitles(),
                    bottomTitles: AxisTitles(),
                    leftTitles: AxisTitles(),
                  ),
                  gridData: const FlGridData(drawVerticalLine: false),
                  borderData: FlBorderData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      fitInsideVertically: true,
                      fitInsideHorizontally: true,
                      getTooltipColor: (_) => scheme.inverseSurface,
                      getTooltipItems: (spots) => [
                        for (final spot in spots)
                          LineTooltipItem(
                            'Month ${spot.x.toInt()}\n${formatMinor(points[spot.x.toInt()].cash, currency)}',
                            TextStyle(color: scheme.onInverseSurface),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [const Text('Today'), Text('Month ${last.month}')],
          ),
        ],
      ),
    );
  }
}
