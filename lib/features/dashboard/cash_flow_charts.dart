part of 'dashboard.dart';

class CashFlowCard extends ConsumerStatefulWidget {
  const CashFlowCard({super.key, required this.snapshot});
  final LedgerSnapshot snapshot;

  @override
  ConsumerState<CashFlowCard> createState() => _CashFlowCardState();
}

class _CashFlowCardState extends ConsumerState<CashFlowCard> {
  _CashFlowRange range = _CashFlowRange.month;
  DateTimeRange? customDates;
  _ChartMode mode = _ChartMode.flow;

  int _ordinal(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      86400000;

  Future<void> _selectRange(_CashFlowRange? value, DateTime now) async {
    if (value == null) return;
    if (value == _CashFlowRange.custom) {
      final dates = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: now,
        initialDateRange: customDates,
      );
      if (!mounted || dates == null) return;
      setState(() {
        customDates = dates;
        range = value;
      });
      return;
    }
    setState(() => range = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final months = range.months;
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Cash flow', 'التدفق النقدي'),
            style: theme.textTheme.titleLarge,
          ),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (months == null)
                SizedBox(
                  width: 198,
                  child: DropdownButton<_ChartMode>(
                    isExpanded: true,
                    value: mode,
                    onChanged: (value) {
                      if (value != null) setState(() => mode = value);
                    },
                    items: [
                      for (final item in _ChartMode.values)
                        DropdownMenuItem(
                          value: item,
                          child: Text(
                            item.label(context),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              SizedBox(
                width: 218,
                child: DropdownButton<_CashFlowRange>(
                  isExpanded: true,
                  value: range,
                  onChanged: (value) => _selectRange(value, now),
                  items: [
                    for (final item in _CashFlowRange.values)
                      DropdownMenuItem(
                        value: item,
                        child: Text(
                          item.label(context),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (months == null) ..._history(now) else ..._forecast(now, months),
        ],
      ),
    );
  }

  List<Widget> _forecast(DateTime today, int months) {
    final snapshot = widget.snapshot;
    final currency = snapshot.currency;
    final theme = Theme.of(context);
    final schedules = ref.watch(recurringProvider);
    final start = DateTime(today.year, today.month + 1);
    final dates = [
      for (var month = 1; month <= months; month++)
        savingsProjectionDate(today, month),
    ];
    final locale = context.finoraDateLocale;
    final dateFormat = DateFormat.yMMMd(locale);
    final monthLabel = DateFormat.MMM(locale);
    final startLabel = dateFormat.format(start);
    final endLabel = dateFormat.format(dates.last);
    return [
      Text(
        context.tr(
          'Scheduled cash flow · $startLabel – $endLabel',
          'التدفق النقدي المجدول · من $startLabel إلى $endLabel',
        ),
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 14),
      schedules.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Text(
          context.tr(
            'Could not load scheduled transactions.',
            'تعذّر تحميل المعاملات المجدولة.',
          ),
        ),
        data: (state) {
          final forecast = projectSavings(
            snapshot,
            state,
            today,
            months: [for (var month = 1; month <= months; month++) month],
          );
          final total = forecast.last;
          final canPlot = forecast.every((point) => point.saved != null);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (total.saved case final saved?)
                Text(
                  formatMinor(saved, currency),
                  style: theme.textTheme.titleLarge,
                ),
              if (total.unspent case final unspent?)
                Text(
                  context.tr(
                    '${formatMinor(unspent, currency)} unspent after goal funding',
                    '${formatMinor(unspent, currency)} متبقٍّ بعد تمويل الأهداف',
                  ),
                ),
              if (canPlot) ...[
                const SizedBox(height: 12),
                _CashFlowPlot(
                  values: [for (final point in forecast) point.saved!],
                  currency: currency,
                  description: context.tr(
                    'Cumulative scheduled cash flow before goal funding',
                    'التدفق النقدي المجدول التراكمي قبل تمويل الأهداف',
                  ),
                  axisLabel: (index) => monthLabel.format(dates[index]),
                  tooltip: (index) => dateFormat.format(dates[index]),
                ),
              ],
              if (!canPlot || total.unspent == null)
                Text(
                  context.tr(
                    'Some projected amounts are unavailable. Check exchange rates and amounts.',
                    'بعض المبالغ المتوقعة غير متاحة. تحقّق من أسعار الصرف والمبالغ.',
                  ),
                ),
              Text(
                context.tr(
                  'Based on scheduled transactions.',
                  'استنادًا إلى المعاملات المجدولة.',
                ),
              ),
            ],
          );
        },
      ),
    ];
  }

  List<Widget> _history(DateTime now) {
    final snapshot = widget.snapshot;
    final currency = snapshot.currency;
    final theme = Theme.of(context);
    final start = range == _CashFlowRange.custom
        ? customDates!.start
        : DateTime(now.year, now.month, now.day - range.days! + 1);
    final end = range == _CashFlowRange.custom ? customDates!.end : now;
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
    final locale = context.finoraDateLocale;
    final dateLabel = DateFormat.MMMd(locale);
    final startLabel = dateLabel.format(start);
    final endLabel = DateFormat.yMMMd(locale).format(end);
    return [
      Text(
        context.tr(
          '$startLabel – $endLabel · Combined in $currency',
          'من $startLabel إلى $endLabel · الإجمالي بعملة $currency',
        ),
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 14),
      if (issue != null)
        Text(
          currencyIssueText(context, issue),
          style: theme.textTheme.bodyMedium,
        )
      else if (!visible)
        SizedBox(
          height: 145,
          child: Center(
            child: Text(
              context.tr(
                'No activity in this date range.',
                'لا يوجد نشاط خلال هذه الفترة.',
              ),
            ),
          ),
        )
      else ...[
        Text(formatMinor(total, currency), style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        _CashFlowPlot(
          values: values,
          currency: currency,
          description: mode.label(context),
          axisLabel: (index) => dateLabel.format(startFor(index)),
          tooltip: (index) => startFor(index) == endFor(index)
              ? dateLabel.format(startFor(index))
              : '${dateLabel.format(startFor(index))} – ${dateLabel.format(endFor(index))}',
        ),
      ],
    ];
  }
}

class _CashFlowPlot extends StatelessWidget {
  const _CashFlowPlot({
    required this.values,
    required this.currency,
    required this.description,
    required this.axisLabel,
    required this.tooltip,
  });

  final List<int> values;
  final String currency, description;
  final String Function(int) axisLabel, tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final divisor = math.pow(10, currencyDigits[currency] ?? 2);
    return Semantics(
      label: context.tr(
        '$description chart in $currency.',
        'مخطط $description بعملة $currency.',
      ),
      child: SizedBox(
        height: 177,
        child: LineChart(
          key: ValueKey((description, values.length)),
          duration: motion(context),
          LineChartData(
            minX: 0,
            maxX: math.max(1, values.length - 1).toDouble(),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (final (index, value) in values.indexed)
                    FlSpot(index.toDouble(), value / divisor),
                ],
                isCurved: true,
                preventCurveOverShooting: true,
                isStrokeCapRound: true,
                gradient: LinearGradient(
                  colors: [
                    scheme.primary,
                    Color.lerp(scheme.primary, scheme.secondary, .54)!,
                  ],
                ),
                barWidth: 2.8,
                dotData: FlDotData(show: values.length == 1),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.primary.withValues(alpha: .23),
                      scheme.primary.withValues(alpha: .015),
                    ],
                  ),
                ),
              ),
            ],
            borderData: FlBorderData(show: false),
            gridData: FlGridData(
              drawVerticalLine: false,
              getDrawingHorizontalLine: (_) => FlLine(
                color: scheme.outline.withValues(alpha: .22),
                dashArray: [3, 5],
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 42,
                  getTitlesWidget: (value, _) => Text(
                    NumberFormat.compact(locale: context.finoraDateLocale)
                        .format(value),
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: math.max(1, (values.length / 4).ceil()).toDouble(),
                  reservedSize: 28,
                  getTitlesWidget: (value, _) => value.toInt() >= values.length
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            axisLabel(value.toInt()),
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
                      '${tooltip(spot.x.toInt())}\n${formatMinor(values[spot.x.toInt()], currency)}',
                      TextStyle(color: scheme.onInverseSurface),
                      textDirection: Directionality.of(context),
                    ),
                ],
              ),
            ),
          ),
        ),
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
    this.compact = false,
    this.smallRing = false,
  });
  final String currency;
  final Map<String, int> categories;
  final String? issue;
  final bool compact;
  final bool smallRing;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = [
      theme.colorScheme.primary,
      dark ? const Color(0xFFF4A0B8) : const Color(0xFFD887B4),
      dark ? const Color(0xFF88B2F1) : const Color(0xFF7289D9),
      dark ? const Color(0xFFF1AD89) : const Color(0xFFD78F79),
      dark ? const Color(0xFF91CBBB) : const Color(0xFF5BA995),
      dark ? const Color(0xFFE6C277) : const Color(0xFFB69048),
    ];
    final list = categories.entries.where((row) => row.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = list.fold(0, (sum, item) => sum + item.value);
    final limit = compact ? 3 : 5;
    final visible = [
      ...list.take(limit),
      if (list.length > limit)
        MapEntry(
          context.tr('Other', 'أخرى'),
          list.skip(limit).fold(0, (sum, item) => sum + item.value),
        ),
    ];
    final divisor = math.pow(10, currencyDigits[currency] ?? 2);
    final ringSize = smallRing ? 80.0 : 110.0;
    final ring = SizedBox(
      height: compact ? ringSize : 126,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: PieChart(
              duration: motion(context),
              PieChartData(
                centerSpaceRadius: smallRing ? 28 : (compact ? 35 : 47),
                sectionsSpace: 3,
                startDegreeOffset: -90,
                sections: [
                  for (final (index, item) in visible.indexed)
                    PieChartSectionData(
                      value: item.value.toDouble(),
                      color: colors[index],
                      showTitle: false,
                      radius: compact ? 11 : 13,
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: dark ? .15 : .44),
                        width: 1,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Center(
            child: Semantics(
              label: context.tr(
                '${formatMinor(total, currency)} total spent',
                'إجمالي الإنفاق ${formatMinor(total, currency)}',
              ),
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    NumberFormat.compact(locale: context.finoraDateLocale)
                        .format(total / divisor),
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(currency, style: theme.textTheme.labelSmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    final legend = Column(
      children: [
        for (final (index, item) in visible.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(Icons.circle, size: 9, color: colors[index]),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.categoryLabel(item.key),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 5),
                if (compact)
                  Text(
                    '${(item.value * 100 / total).toStringAsFixed(0)}%',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  Flexible(
                    flex: 2,
                    child: Text(
                      '${formatMinor(item.value, currency)} · ${(item.value * 100 / total).toStringAsFixed(0)}%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );

    return GlassPanel(
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: _FitDashboardContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('Spending by category', 'الإنفاق حسب الفئة'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (issue != null)
              Text(
                currencyIssueText(context, issue!),
                style: theme.textTheme.bodyMedium,
              )
            else if (visible.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: compact ? 8 : 24),
                child: Text(
                  context.tr(
                    'Category totals appear after you record spending.',
                    'تظهر إجماليات الفئات بعد تسجيل المصروفات.',
                  ),
                ),
              )
            else if (compact)
              Row(
                children: [
                  SizedBox(width: ringSize, child: ring),
                  SizedBox(width: smallRing ? 8 : 12),
                  Expanded(child: legend),
                ],
              )
            else ...[
              ring,
              const SizedBox(height: 9),
              legend,
            ],
          ],
        ),
      ),
    );
  }
}
