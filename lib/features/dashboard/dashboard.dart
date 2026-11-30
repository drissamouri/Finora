import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../app/windows_caption.dart';
import '../../core/currency_reporting.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/repository.dart';
import '../../core/savings_projection.dart';
import '../accounts/accounts.dart';
import '../transactions/transactions.dart';

String currencyIssueText(BuildContext context, String issue) {
  const missingRates = 'Add exchange rates in Settings for ';
  if (issue.startsWith(missingRates)) {
    final pairs = issue
        .substring(missingRates.length)
        .replaceAll(' on or before ', ' في أو قبل ')
        .replaceAll(', ', '، ');
    return context.tr(issue, 'أضف أسعار الصرف التالية في الإعدادات. $pairs');
  }
  return switch (issue) {
    'A converted total is too large to display.' => context.tr(
      issue,
      'أحد الإجماليات بعد تحويل العملة يتجاوز الحد المسموح لعرضه.',
    ),
    _ => issue,
  };
}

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
    final scheduleState = ref.watch(recurringProvider);
    final schedules = scheduleState.value;
    final remaining = schedules == null
        ? null
        : projectMonthEndBalances(snapshot, schedules, now);
    final theme = Theme.of(context);
    final balance = _BalanceCard(snapshot: snapshot, report: report);
    final outlook = _MonthOutlook(
      accounts: snapshot.standaloneAccounts
          .where((account) => !account.archived)
          .toList(),
      remaining: remaining,
      loading: scheduleState.isLoading,
    );

    return LayoutBuilder(
      builder: (context, size) {
        final desktop =
            size.maxWidth >= 675 ||
            (usesWindowsCaption && size.maxWidth >= 600);
        final compact = !desktop || size.maxHeight < 475;
        final showActivity = size.maxWidth >= 1010;
        final spending = SpendingCard(
          currency: snapshot.currency,
          categories: report.activity?.byCategory ?? const {},
          issue: report.activityIssue,
          compact: compact,
          smallRing: desktop && compact,
        );
        final history = _IncomeHistoryCard(
          snapshot: snapshot,
          today: now,
          compact: compact,
        );
        final Widget panels;
        if (desktop) {
          final overview = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 6, child: balance),
                    const SizedBox(width: 14),
                    Expanded(flex: 4, child: outlook),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 6, child: history),
                    const SizedBox(width: 14),
                    Expanded(flex: 4, child: spending),
                  ],
                ),
              ),
            ],
          );
          panels = showActivity
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 8, child: overview),
                    const SizedBox(width: 16),
                    Expanded(flex: 3, child: _ActivityCard(snapshot: snapshot)),
                  ],
                )
              : overview;
        } else {
          panels = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              balance,
              const SizedBox(height: 11),
              outlook,
              const SizedBox(height: 11),
              spending,
              if (size.maxHeight > 620) ...[
                const SizedBox(height: 11),
                history,
              ],
            ],
          );
        }
        return Padding(
          padding: EdgeInsets.fromLTRB(
            desktop ? 20 : 15,
            2,
            desktop ? 20 : 15,
            desktop ? 20 : 5,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: FittedBox(
              alignment: Alignment.topCenter,
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: (size.maxWidth - (desktop ? 40 : 30)).clamp(
                  280.0,
                  double.infinity,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        3,
                        3,
                        0,
                        12,
                      ),
                      child: Text(
                        DateFormat.yMMMM(context.finoraDateLocale).format(now),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    panels,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.snapshot, required this.report});
  final LedgerSnapshot snapshot;
  final CurrencyReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final opaque = GlassEffects.of(context)?.opaque == true;
    final curve = BorderRadius.circular(GlassShape.card);
    final palette = BalancePalette.of(context);
    final primary = palette.foreground;
    final secondary = primary.withValues(alpha: .94);
    String amount(int? value) =>
        value == null ? '—' : formatMinor(value, snapshot.currency);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: curve,
        boxShadow: [
          if (!opaque)
            BoxShadow(
              color: palette.shadow.withValues(alpha: dark ? .29 : .26),
              blurRadius: 30,
              spreadRadius: -4,
              offset: const Offset(0, 10),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: curve,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: curve,
            border: Border.all(
              color: Colors.white.withValues(alpha: dark ? .19 : .48),
            ),
            color: palette.background,
            gradient: opaque
                ? null
                : LinearGradient(
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                    colors: palette.gradient,
                  ),
          ),
          child: Stack(
            children: [
              if (!opaque)
                PositionedDirectional(
                  end: -44,
                  top: -90,
                  child: IgnorePointer(
                    child: Container(
                      width: 225,
                      height: 225,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .14),
                        ),
                        gradient: RadialGradient(
                          colors: [
                            Colors.white.withValues(alpha: .10),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 16,
                          color: secondary,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          context.tr('Net worth', 'صافي الثروة'),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        amount(report.balances?.netWorth),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: primary,
                        ),
                      ),
                    ),
                    Text(
                      context.tr(
                        'All account balances combined',
                        'إجمالي أرصدة جميع الحسابات',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                    if (report.balanceIssue case final issue?)
                      Text(
                        currencyIssueText(context, issue),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                        ),
                      ),
                    if (snapshot.accounts.isEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: primary),
                        onPressed: () =>
                            showAccountEditor(context, snapshot.currency),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(context.tr('Add an account', 'إضافة حساب')),
                      )
                    else ...[
                      const SizedBox(height: 13),
                      Divider(height: 1, color: primary.withValues(alpha: .25)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final (label, minor) in [
                            (
                              context.tr('Income', 'الدخل'),
                              report.activity?.income,
                            ),
                            (
                              context.tr('Expenses', 'المصروفات'),
                              report.activity?.expenses,
                            ),
                          ])
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    label,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: secondary,
                                    ),
                                  ),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(
                                      amount(minor),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(color: primary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthOutlook extends StatelessWidget {
  const _MonthOutlook({
    required this.accounts,
    required this.remaining,
    required this.loading,
  });

  final List<LedgerAccount> accounts;
  final Map<String, int?>? remaining;
  final bool loading;

  Widget _row(BuildContext context, LedgerAccount account) {
    final theme = Theme.of(context);
    final amount = remaining?[account.id];
    final formatted = amount == null
        ? context.tr('Unavailable', 'غير متاح')
        : formatMinor(amount, account.currency);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              account.name,
              style: theme.textTheme.labelLarge,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 4,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                formatted,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: amount != null && amount < 0
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showBalances(BuildContext context) => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(
        dialog.tr(
          'Projected month-end balances',
          'الأرصدة المتوقعة بنهاية الشهر',
        ),
      ),
      content: SizedBox(
        width: 400,
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: accounts.length,
          separatorBuilder: (_, _) => const Divider(height: 12),
          itemBuilder: (context, index) => _row(context, accounts[index]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(dialog.tr('Done', 'تم')),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return GlassPanel(
      emphasis: true,
      padding: const EdgeInsets.fromLTRB(17, 14, 17, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.savings_outlined, size: 16, color: color),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  context.tr('Left this month', 'المتبقي هذا الشهر'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            accounts.isEmpty
                ? context.tr(
                    'Add an account to see its projection.',
                    'أضف حسابًا لعرض رصيده المتوقع.',
                  )
                : remaining != null
                ? context.tr(
                    'Projected month-end balances',
                    'الأرصدة المتوقعة بنهاية الشهر',
                  )
                : loading
                ? context.tr(
                    'Calculating account balances…',
                    'جارٍ احتساب أرصدة الحسابات…',
                  )
                : context.tr(
                    'Account projections are unavailable.',
                    'توقعات أرصدة الحسابات غير متاحة.',
                  ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (remaining != null && accounts.isNotEmpty) ...[
            const SizedBox(height: 5),
            for (final account in accounts.take(3)) _row(context, account),
            if (accounts.length > 3)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => _showBalances(context),
                  child: Text(
                    context.tr('View all accounts', 'عرض جميع الحسابات'),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _IncomeHistoryCard extends StatelessWidget {
  const _IncomeHistoryCard({
    required this.snapshot,
    required this.today,
    required this.compact,
  });
  final LedgerSnapshot snapshot;
  final DateTime today;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final months = [
      for (var offset = -3; offset <= 0; offset++)
        DateTime(today.year, today.month + offset),
    ];
    final monthLabel = DateFormat.MMM(context.finoraDateLocale);
    final data = months
        .map(
          (date) => currencyActivity(
            snapshot.accounts,
            snapshot.entries,
            currency: snapshot.currency,
            rates: snapshot.rates,
            start: date,
            through: date.month == today.month && date.year == today.year
                ? today
                : DateTime(date.year, date.month + 1, 0),
          ),
        )
        .toList();
    final scheme = Theme.of(context).colorScheme;
    final gain = scheme.primary;
    final spend = scheme.secondary;
    final complete = data.every((row) => row.$1 != null);
    final values = complete
        ? data.map((row) => row.$1!).toList()
        : const <CurrencyActivity>[];
    final divisor = math.pow(10, currencyDigits[snapshot.currency] ?? 2);
    final min = values.fold(0, (total, row) => math.min(total, row.expenses));
    final max = values.fold(
      1,
      (total, row) => math.max(total, math.max(row.income, row.expenses)),
    );
    final hasValues = values.any((row) => row.income != 0 || row.expenses != 0);
    return GlassPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Income & spending', 'الدخل والإنفاق'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final (label, color) in [
                (context.tr('Income', 'الدخل'), gain),
                (context.tr('Expenses', 'المصروفات'), spend),
              ]) ...[
                Icon(Icons.circle, size: 8, color: color),
                const SizedBox(width: 6),
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(width: 11),
              ],
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: compact ? 105 : 224,
            child: !complete
                ? Center(
                    child: Text(
                      currencyIssueText(
                        context,
                        data.firstWhere((row) => row.$2 != null).$2!,
                      ),
                    ),
                  )
                : !hasValues
                ? Center(
                    child: Text(
                      context.tr(
                        'Recorded income and spending will appear here.',
                        'سيظهر هنا الدخل والإنفاق المسجّلان.',
                      ),
                    ),
                  )
                : Semantics(
                    label: context.tr(
                      'Recorded income and spending for the last four months',
                      'الدخل والإنفاق المسجّلان خلال الأشهر الأربعة الأخيرة',
                    ),
                    child: BarChart(
                      BarChartData(
                        minY: min * 1.16 / divisor,
                        maxY: max * 1.16 / divisor,
                        borderData: FlBorderData(show: false),
                        gridData: FlGridData(
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: scheme.outline.withValues(alpha: .18),
                            strokeWidth: 1,
                            dashArray: [3, 5],
                          ),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          leftTitles: const AxisTitles(),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: 1,
                              reservedSize: 22,
                              getTitlesWidget: (value, _) {
                                final index = value.toInt();
                                if (index < 0 || index >= months.length) {
                                  return const SizedBox.shrink();
                                }
                                return Text(
                                  monthLabel.format(months[index]),
                                  style: Theme.of(context).textTheme.labelSmall,
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: [
                          for (final (index, row) in values.indexed)
                            BarChartGroupData(
                              x: index,
                              barsSpace: 5,
                              barRods: [
                                for (final (minor, color) in [
                                  (row.income, gain),
                                  (row.expenses, spend),
                                ])
                                  BarChartRodData(
                                    toY: minor / divisor,
                                    color: color,
                                    width: compact ? 9 : 12,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                              ],
                            ),
                        ],
                      ),
                      duration: motion(context),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.snapshot});
  final LedgerSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Recent activity', 'النشاط الأخير'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          if (snapshot.entries.isEmpty)
            Text(
              context.tr(
                'Your recent transactions will appear here.',
                'ستظهر هنا معاملاتك الأخيرة.',
              ),
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            )
          else
            for (final entry in snapshot.entries.take(4))
              EntryTile(entry: entry, snapshot: snapshot),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              onPressed: () => context.go('/transactions'),
              label: Text(context.tr('View transactions', 'عرض المعاملات')),
            ),
          ),
        ],
      ),
    );
  }
}

enum _ChartMode {
  flow('Net cash flow', 'صافي التدفق النقدي'),
  income('Income', 'الدخل'),
  expenses('Expenses', 'المصروفات'),
  balance('Cash balance', 'الرصيد النقدي');

  const _ChartMode(this.english, this.arabic);
  final String english, arabic;
  String label(BuildContext context) => context.tr(english, arabic);
}

enum _CashFlowRange {
  week('Past 7 days', 'آخر 7 أيام', days: 7),
  month('Past 30 days', 'آخر 30 يومًا', days: 30),
  quarter('Next 3 months', 'الأشهر الثلاثة المقبلة', months: 3),
  halfYear('Next 6 months', 'الأشهر الستة المقبلة', months: 6),
  year('Next 12 months', 'الأشهر الـ12 المقبلة', months: 12),
  custom('Custom history', 'فترة سابقة مخصّصة');

  const _CashFlowRange(this.english, this.arabic, {this.days, this.months});
  final String english, arabic;
  final int? days, months;
  String label(BuildContext context) => context.tr(english, arabic);
}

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
    );
  }
}
