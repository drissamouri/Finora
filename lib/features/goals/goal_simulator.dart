import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../core/finora_data.dart';
import '../../core/money.dart';
import '../../core/planning.dart';
import '../../core/savings.dart';

class GoalSimulator extends StatefulWidget {
  const GoalSimulator({super.key, required this.goal});
  final LedgerGoal goal;

  @override
  State<GoalSimulator> createState() => _GoalSimulatorState();
}

class _GoalSimulatorState extends State<GoalSimulator> {
  late final initial = TextEditingController(
    text: editMinor(widget.goal.allocated, widget.goal.currency),
  );
  late final target = TextEditingController(
    text: editMinor(widget.goal.target, widget.goal.currency),
  );
  final amount = TextEditingController(text: '0'),
      rate = TextEditingController(text: '0');
  Cadence cadence = Cadence.monthly;
  late DateTime? due = widget.goal.due;
  final today = DateTime.now();
  late final Listenable inputs = Listenable.merge([
    initial,
    target,
    amount,
    rate,
  ]);

  @override
  void dispose() {
    for (final item in [initial, target, amount, rate]) {
      item.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currency = widget.goal.currency;
    final colors = Theme.of(context).colorScheme;
    final locale = context.finoraDateLocale;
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
                  context.tr('Savings simulator', 'محاكي الادخار'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                tooltip: context.tr('Close', 'إغلاق'),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AmountField(
            controller: initial,
            currency: currency,
            label: context.tr('Starting amount', 'المبلغ الابتدائي'),
          ),
          const SizedBox(height: 10),
          AmountField(
            controller: target,
            currency: currency,
            label: context.tr('Target amount', 'المبلغ المستهدف'),
          ),
          const SizedBox(height: 10),
          AmountField(
            controller: amount,
            currency: currency,
            label: context.tr('Contribution amount', 'مبلغ المساهمة'),
          ),
          const SizedBox(height: 10),
          ChoiceField(
            label: context.tr('Contribution frequency', 'وتيرة المساهمات'),
            value: cadence,
            options: {
              Cadence.weekly: context.tr(Cadence.weekly.label, 'أسبوعياً'),
              Cadence.fortnightly: context.tr(
                Cadence.fortnightly.label,
                'كل أسبوعين',
              ),
              Cadence.monthly: context.tr(Cadence.monthly.label, 'شهرياً'),
            },
            onChanged: (value) {
              if (value != null) setState(() => cadence = value);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: context.tr(
                'Estimated annual interest',
                'الفائدة السنوية المقدّرة',
              ),
              suffixText: context.tr('%', '٪'),
            ),
          ),
          const SizedBox(height: 10),
          DateField(
            label: context.tr(
              'Compare with target date',
              'المقارنة بالتاريخ المستهدف',
            ),
            value: due,
            optional: true,
            onChanged: (value) => setState(() => due = value),
          ),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: inputs,
            builder: (context, _) {
              try {
                final startBalance = parseMinor(initial.text, currency);
                final goal = parseMinor(target.text, currency);
                final payment = parseMinor(amount.text, currency);
                final interest = parseMinor(rate.text, 'USD');
                if (startBalance < 0 ||
                    goal <= 0 ||
                    payment < 0 ||
                    interest < 0 ||
                    interest > 5000) {
                  throw FormatException(
                    context.tr(
                      'Use a positive target, nonnegative amounts, and an annual rate from 0 to 50%.',
                      'أدخل مبلغاً مستهدفاً أكبر من الصفر ومبالغ غير سالبة ومعدل فائدة سنوياً من ٠ إلى ٥٠٪.',
                    ),
                  );
                }
                final points = projectSavings(
                  from: today,
                  initial: startBalance,
                  target: goal,
                  contribution: payment,
                  annualRateBps: interest,
                  cadence: cadence,
                );
                final end = points.last;
                final reached = end.balance >= goal;
                final completion = DateFormat.yMMMd(locale).format(end.date);
                final divisor = math.pow(10, currencyDigits[currency] ?? 2);
                final stride = math.max(1, points.length ~/ 48);
                final chart = [
                  for (var i = 0; i < points.length - 1; i += stride)
                    FlSpot(i.toDouble(), points[i].balance / divisor),
                  FlSpot((points.length - 1).toDouble(), end.balance / divisor),
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      reached
                          ? context.tr(
                              'Estimated completion · $completion',
                              'الاكتمال المقدّر · $completion',
                            )
                          : context.tr(
                              'The target is beyond the current projection.',
                              'لن يتحقق الهدف ضمن المدة المتوقعة حالياً.',
                            ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (due != null && reached)
                      Text(
                        end.date.isAfter(dayOnly(due!))
                            ? context.tr(
                                'After your target date',
                                'بعد التاريخ المستهدف',
                              )
                            : context.tr(
                                'On or before your target date',
                                'في التاريخ المستهدف أو قبله',
                              ),
                      ),
                    if (points.length > 1) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        label: context.tr(
                          'Projected ending allocation ${formatMinor(end.balance, currency)}',
                          'المبلغ المتوقع عند نهاية المحاكاة ${formatMinor(end.balance, currency)}',
                        ),
                        child: SizedBox(
                          height: 130,
                          child: LineChart(
                            duration: motion(context),
                            LineChartData(
                              lineBarsData: [
                                LineChartBarData(
                                  spots: chart,
                                  color: colors.primary,
                                  barWidth: 2.5,
                                  dotData: const FlDotData(show: false),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    color: colors.primary.withValues(
                                      alpha: .15,
                                    ),
                                  ),
                                ),
                              ],
                              titlesData: const FlTitlesData(
                                topTitles: AxisTitles(),
                                leftTitles: AxisTitles(),
                                rightTitles: AxisTitles(),
                                bottomTitles: AxisTitles(),
                              ),
                              borderData: FlBorderData(show: false),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'This projection assumes fixed contributions and prorated interest. Changes here are for the projection only.',
                        'يفترض هذا التوقع مساهمات ثابتة وفائدة محسوبة حسب المدة. التغييرات هنا مخصصة للمحاكاة فقط.',
                      ),
                    ),
                  ],
                );
              } on FormatException catch (error) {
                return Text(
                  context.tr(error.message, switch (error.message) {
                    'Unsupported currency.' => 'العملة غير مدعومة.',
                    'Enter a valid amount.' => 'أدخل مبلغاً صالحاً.',
                    'Amount is too large.' => 'المبلغ أكبر من الحد المسموح.',
                    final message when message.startsWith('Use at most ') =>
                      'استخدم عدداً من المنازل العشرية يناسب العملة.',
                    _ => error.message,
                  }),
                  style: TextStyle(color: negative(context)),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
