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
import '../../core/finora_data.dart';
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
      accounts: snapshot.activeAccounts.toList(),
      remaining: remaining,
      loading: scheduleState.isLoading,
    );

    final forecasts = schedules == null
        ? null
        : projectSavings(snapshot, schedules, now, months: const [3, 6, 12]);

    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 850;
        final desktop = size.maxWidth >= (usesWindowsCaption ? 600 : 675);
        final compact = !desktop || size.maxHeight < 565;
        final gap = desktop ? 14.0 : 9.0;
        final history = _IncomeHistoryCard(
          snapshot: snapshot,
          today: now,
          compact: compact,
        );
        final spending = SpendingCard(
          currency: snapshot.currency,
          categories: report.activity?.byCategory ?? const {},
          issue: report.activityIssue,
          compact: compact,
          smallRing: compact,
        );
        final balanceHeight = report.balanceIssue == null ? 196.0 : 256.0;
        final outlookHeight =
            98.0 + math.min(snapshot.activeAccounts.length, 5) * 28;
        final spendingHeight = compact ? 180.0 : 298.0;
        final outlookPanel = _DashboardPanel(outlookHeight, outlook);
        final balancePanel = _DashboardPanel(balanceHeight, balance);
        final forecastPanel = _DashboardPanel(
          wide ? 197 : 146,
          _SavingsForecastCard(
            currency: snapshot.currency,
            forecasts: forecasts,
            loading: scheduleState.isLoading,
            horizontal: !wide,
          ),
        );
        final historyPanel = _DashboardPanel(compact ? 168 : 185, history);
        final spendingPanel = _DashboardPanel(spendingHeight, spending);
        final Widget panels;
        if (desktop) {
          panels = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: wide ? 4 : 5,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: balancePanel),
                    SizedBox(width: gap),
                    Expanded(flex: 4, child: outlookPanel),
                    if (wide) ...[
                      SizedBox(width: gap),
                      Expanded(flex: 4, child: forecastPanel),
                    ],
                  ],
                ),
              ),
              SizedBox(height: gap),
              Expanded(
                flex: wide ? 6 : 7,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: historyPanel),
                    SizedBox(width: gap),
                    Expanded(flex: 4, child: spendingPanel),
                    if (wide) ...[
                      SizedBox(width: gap),
                      Expanded(
                        flex: 4,
                        child: _DashboardPanel(
                          345,
                          _ActivityCard(snapshot: snapshot),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!wide) ...[
                SizedBox(height: gap),
                Expanded(flex: 4, child: forecastPanel),
              ],
            ],
          );
        } else {
          final slots = [
            balancePanel,
            outlookPanel,
            forecastPanel,
            spendingPanel,
            if (size.maxHeight >= 660) historyPanel,
          ];
          panels = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, slot) in slots.indexed) ...[
                if (index > 0) SizedBox(height: gap),
                Expanded(flex: slot.minHeight.round(), child: slot),
              ],
            ],
          );
        }
        return Padding(
          padding: EdgeInsets.fromLTRB(
            desktop ? 20 : 15,
            2,
            desktop ? 20 : 15,
            desktop ? 20 : 7,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(3, 3, 0, 10),
                child: Text(
                  DateFormat.yMMMM(context.finoraDateLocale).format(now),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(child: panels),
            ],
          ),
        );
      },
    );
  }
}

class _FitDashboardContent extends StatelessWidget {
  const _FitDashboardContent({
    required this.child,
    this.alignment = AlignmentDirectional.topStart,
  });

  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (!bounds.hasBoundedHeight) return child;
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: SizedBox(width: bounds.maxWidth, child: child),
      );
    },
  );
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel(this.minHeight, this.child);

  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final minimum = minHeight * MediaQuery.textScalerOf(context).scale(1);
      if (bounds.maxHeight >= minimum || bounds.maxHeight <= 0) return child;
      final scale = bounds.maxHeight / minimum;
      return FittedBox(
        child: SizedBox(
          width: bounds.maxWidth / scale,
          height: minimum,
          child: child,
        ),
      );
    },
  );
}

class _SavingsForecastCard extends StatelessWidget {
  const _SavingsForecastCard({
    required this.currency,
    required this.forecasts,
    required this.loading,
    required this.horizontal,
  });

  final String currency;
  final List<SavingsProjection>? forecasts;
  final bool loading, horizontal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = forecasts;
    return GlassPanel(
      emphasis: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Builder(
        builder: (context) {
          Widget amount(
            SavingsProjection projection, {
            required bool alignEnd,
          }) {
            final minor = projection.unspent;
            return FittedBox(
              fit: BoxFit.scaleDown,
              alignment: alignEnd
                  ? AlignmentDirectional.centerEnd
                  : AlignmentDirectional.centerStart,
              child: Text(
                minor == null ? '—' : formatMinor(minor, currency),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: minor != null && minor < 0
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
              ),
            );
          }

          String period(SavingsProjection projection) => context.tr(
            '${projection.months} months',
            '${projection.months} أشهر',
          );

          return _FitDashboardContent(
            alignment: AlignmentDirectional.centerStart,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  context.tr('Potential savings', 'الادخار المحتمل'),
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  context.tr(
                    'After scheduled expenses and goals',
                    'بعد المصروفات المجدولة والأهداف',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                if (rows == null)
                  Text(
                    loading
                        ? context.tr('Calculating…', 'جارٍ الحساب…')
                        : context.tr('Forecast unavailable', 'التوقع غير متاح'),
                    style: theme.textTheme.bodySmall,
                  )
                else if (horizontal)
                  Row(
                    children: [
                      for (final (index, projection) in rows.indexed) ...[
                        if (index > 0) const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                period(projection),
                                style: theme.textTheme.bodySmall,
                              ),
                              amount(projection, alignEnd: false),
                            ],
                          ),
                        ),
                      ],
                    ],
                  )
                else
                  for (final projection in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              period(projection),
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          Flexible(child: amount(projection, alignEnd: true)),
                        ],
                      ),
                    ),
              ],
            ),
          );
        },
      ),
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
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
                  child: _FitDashboardContent(
                    alignment: AlignmentDirectional.centerStart,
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
                            'Account balances excluding goal savings',
                            'أرصدة الحسابات باستثناء مدخرات الأهداف',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: secondary,
                          ),
                        ),
                        if (report.balanceIssue case final issue?)
                          Tooltip(
                            message: currencyIssueText(context, issue),
                            child: Text(
                              currencyIssueText(context, issue),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: secondary,
                              ),
                            ),
                          ),
                        if (snapshot.accounts.isEmpty)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: primary,
                            ),
                            onPressed: () =>
                                showAccountEditor(context, snapshot.currency),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(
                              context.tr('Add an account', 'إضافة حساب'),
                            ),
                          )
                        else ...[
                          const SizedBox(height: 13),
                          Divider(
                            height: 1,
                            color: primary.withValues(alpha: .25),
                          ),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        label,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: secondary),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment:
                                            AlignmentDirectional.centerStart,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return GlassPanel(
      emphasis: true,
      padding: const EdgeInsets.fromLTRB(17, 14, 17, 14),
      child: _FitDashboardContent(
        alignment: AlignmentDirectional.centerStart,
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
              if (accounts.length <= 5)
                for (final account in accounts) _row(context, account)
              else
                SizedBox(
                  height: 135,
                  child: Scrollbar(
                    child: ListView.builder(
                      primary: false,
                      padding: EdgeInsets.zero,
                      itemCount: accounts.length,
                      itemBuilder: (context, index) =>
                          _row(context, accounts[index]),
                    ),
                  ),
                ),
            ],
          ],
        ),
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
          Expanded(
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
      child: _FitDashboardContent(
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
