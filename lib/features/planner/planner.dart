import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/finora_data.dart';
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
  conservative('Conservative', 'متحفّظ'),
  expected('Expected', 'متوقّع'),
  optimistic('Optimistic', 'متفائل'),
  custom('Custom', 'مخصّص');

  const _Scenario(this.english, this.arabic);
  final String english, arabic;
  String label(BuildContext context) => context.tr(english, arabic);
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
              Text(
                context.tr('What-if forecast', 'توقعات حسب السيناريو'),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                historicMonths == 0
                    ? context.tr(
                        'Enter your monthly assumptions to start a hypothetical projection.',
                        'أدخل افتراضاتك الشهرية لبدء توقعاتك.',
                      )
                    : context.tr(
                        'Presets use your last $historicMonths closed month(s) with income or spending. Edit the assumptions to explore changes.',
                        'تستند السيناريوهات الجاهزة إلى آخر $historicMonths من الأشهر المكتملة التي شهدت دخلًا أو إنفاقًا. عدّل الافتراضات لترى أثر التغييرات.',
                      ),
              ),
              const SizedBox(height: 12),
              ChoiceField(
                label: context.tr('Scenario', 'السيناريو'),
                value: scenario,
                options: {
                  for (final item in _Scenario.values)
                    item: item.label(context),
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
                    for (final (months, arabic) in [
                      (1, 'شهر واحد'),
                      (3, '3 أشهر'),
                      (6, '6 أشهر'),
                      (12, 'سنة واحدة'),
                      (24, 'سنتان'),
                      (60, '5 سنوات'),
                    ])
                      ChoiceChip(
                        label: Text(
                          context.tr(
                            months < 12 ? '$months mo' : '${months ~/ 12} yr',
                            arabic,
                          ),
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
                      label: context.tr('Monthly income', 'الدخل الشهري'),
                    ),
                    AmountField(
                      controller: expense,
                      currency: currency,
                      label: context.tr(
                        'Monthly expenses',
                        'المصروفات الشهرية',
                      ),
                    ),
                    AmountField(
                      controller: allocation,
                      currency: currency,
                      label: context.tr(
                        'Monthly goal allocation',
                        'المبلغ الشهري المخصّص للأهداف',
                      ),
                    ),
                    AmountField(
                      controller: principal,
                      currency: currency,
                      label: context.tr(
                        'Monthly principal payment',
                        'السداد الشهري لأصل الدين',
                      ),
                    ),
                    rateField(
                      context.tr('Annual income growth', 'نمو الدخل السنوي'),
                      growth,
                    ),
                    rateField(
                      context.tr(
                        'Annual expense inflation',
                        'ارتفاع المصروفات السنوي',
                      ),
                      inflation,
                    ),
                    AmountField(
                      controller: oneTime,
                      currency: currency,
                      label: context.tr(
                        'One-time income or purchase',
                        'دخل أو شراء لمرة واحدة',
                      ),
                      signed: true,
                    ),
                    numberField(
                      context.tr(
                        'One-time event month',
                        'شهر العملية لمرة واحدة',
                      ),
                      movementMonth,
                    ),
                    numberField(
                      context.tr('Projection months', 'عدد أشهر التوقع'),
                      horizon,
                    ),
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
              Text(
                context.tr(
                  'Rates are prorated monthly. Goal allocations are virtual. Include debt interest in expenses and enter principal separately.',
                  'تُحسب المعدلات على أساس شهري. مخصصات الأهداف افتراضية. أدرج فوائد الديون ضمن المصروفات، وأدخل أصل الدين في خانة منفصلة.',
                ),
              ),
              const SizedBox(height: 10),
              if (error != null)
                Text(
                  _plannerError(context, error!),
                  style: TextStyle(color: negative(context)),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    context.tr('Save as custom scenario', 'حفظ كسيناريو مخصّص'),
                  ),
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
                  _plannerError(context, exception.message),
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
            context.tr(
              'Projected after ${last.month} month${last.month == 1 ? '' : 's'}',
              'النتائج المتوقعة في الشهر ${last.month}',
            ),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 10,
            children: [
              for (final (label, value) in [
                (context.tr('Cash balance', 'الرصيد النقدي'), last.cash),
                (context.tr('Net worth', 'صافي الثروة'), last.netWorth),
                (context.tr('Debt balance', 'رصيد الدين'), last.debt),
                (
                  context.tr('Goal allocations', 'مخصصات الأهداف'),
                  last.allocated,
                ),
                (
                  context.tr('Income in final month', 'دخل الشهر الأخير'),
                  last.income,
                ),
                (
                  context.tr('Expenses in final month', 'مصروفات الشهر الأخير'),
                  last.expenses,
                ),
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
          Text(
            context.tr(
              'Projected cash balance · $currency',
              'الرصيد النقدي المتوقع · $currency',
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            label: context.tr(
              'Projected cash balance in $currency. ${formatMinor(last.cash, currency)} at month ${last.month}.',
              'الرصيد النقدي المتوقع بعملة $currency. ${formatMinor(last.cash, currency)} في الشهر ${last.month}.',
            ),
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
                            '${context.tr('Month ${spot.x.toInt()}', 'الشهر ${spot.x.toInt()}')}\n${formatMinor(points[spot.x.toInt()].cash, currency)}',
                            TextStyle(color: scheme.onInverseSurface),
                            textDirection: Directionality.of(context),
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
            textDirection: TextDirection.ltr,
            children: [
              Text(context.tr('Today', 'اليوم')),
              Text(context.tr('Month ${last.month}', 'الشهر ${last.month}')),
            ],
          ),
        ],
      ),
    );
  }
}

String _plannerError(BuildContext context, String error) =>
    context.tr(error, switch (error) {
      'Enter a horizon and one-time month between 1 and 120.' =>
        'اختر عدد أشهر التوقع وشهر العملية لمرة واحدة بين 1 و120.',
      'Monthly amounts must be zero or greater.' =>
        'يجب ألا تقل المبالغ الشهرية عن صفر.',
      'Use annual rates between −50% and 50%.' =>
        'أدخل معدلات سنوية بين ‎−50٪ و50٪.',
      'Finora could not save the change. Try again.' =>
        'تعذّر حفظ السيناريو. حاول مرة أخرى.',
      _ => 'أدخل مبلغًا صالحًا.',
    });
