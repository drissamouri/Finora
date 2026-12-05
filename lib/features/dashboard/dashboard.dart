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

part 'cash_flow_charts.dart';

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
        final gap = desktop ? 13.0 : 10.0;
        final balance = _BalanceCard(
          snapshot: snapshot,
          report: report,
          ring: !desktop && size.maxWidth >= 350 && size.maxHeight >= 535,
        );
        final history = _IncomeHistoryCard(
          snapshot: snapshot,
          today: now,
          compact: compact,
          line: desktop && theme.brightness == Brightness.dark,
        );
        final spending = SpendingCard(
          currency: snapshot.currency,
          categories: report.activity?.byCategory ?? const {},
          issue: report.activityIssue,
          compact: compact,
          smallRing: compact,
        );
        final balanceHeight = report.balanceIssue == null ? 204.0 : 256.0;
        final outlookHeight =
            98.0 + math.min(snapshot.activeAccounts.length, 5) * 28;
        final spendingHeight = compact ? 180.0 : 298.0;
        final outlookPanel = _DashboardPanel(outlookHeight, outlook);
        final balancePanel = _DashboardPanel(balanceHeight, balance);
        final forecastPanel = _DashboardPanel(
          desktop ? 165 : 130,
          _SavingsForecastCard(
            currency: snapshot.currency,
            forecasts: forecasts,
            loading: scheduleState.isLoading,
          ),
        );
        final historyPanel = _DashboardPanel(compact ? 168 : 185, history);
        final spendingPanel = _DashboardPanel(spendingHeight, spending);
        final Widget panels;
        if (wide) {
          panels = Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 5, child: balancePanel),
                          SizedBox(width: gap),
                          Expanded(flex: 4, child: forecastPanel),
                        ],
                      ),
                    ),
                    SizedBox(height: gap),
                    Expanded(
                      flex: 7,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 5, child: historyPanel),
                          SizedBox(width: gap),
                          Expanded(flex: 4, child: spendingPanel),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: outlookPanel),
                    SizedBox(height: gap),
                    Expanded(
                      flex: 7,
                      child: _DashboardPanel(
                        345,
                        _ActivityCard(snapshot: snapshot),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        } else if (desktop) {
          panels = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 5,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: balancePanel),
                    SizedBox(width: gap),
                    Expanded(flex: 4, child: outlookPanel),
                  ],
                ),
              ),
              SizedBox(height: gap),
              Expanded(
                flex: 7,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: historyPanel),
                    SizedBox(width: gap),
                    Expanded(flex: 4, child: spendingPanel),
                  ],
                ),
              ),
              SizedBox(height: gap),
              Expanded(flex: 4, child: forecastPanel),
            ],
          );
        } else {
          final slots = [
            balancePanel,
            forecastPanel,
            outlookPanel,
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
  });

  final String currency;
  final List<SavingsProjection>? forecasts;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = forecasts;
    return GlassPanel(
      emphasis: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Builder(
        builder: (context) {
          Widget amount(SavingsProjection projection) {
            final minor = projection.unspent;
            return FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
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
                else
                  Row(
                    children: [
                      for (final (index, projection) in rows.indexed) ...[
                        if (index > 0) const SizedBox(width: 8),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: .075,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 7,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    period(projection),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  amount(projection),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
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
  const _BalanceCard({
    required this.snapshot,
    required this.report,
    required this.ring,
  });
  final LedgerSnapshot snapshot;
  final CurrencyReport report;
  final bool ring;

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
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  amount(report.balances?.netWorth),
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    color: primary,
                                  ),
                                ),
                              ),
                            ),
                            if (report.activity case final activity?
                                when ring) ...[
                              const SizedBox(width: 10),
                              _MonthlyBalanceRing(activity: activity),
                            ],
                          ],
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

class _MonthlyBalanceRing extends StatelessWidget {
  const _MonthlyBalanceRing({required this.activity});

  final CurrencyActivity activity;

  @override
  Widget build(BuildContext context) {
    final income = math.max(activity.income, 0);
    final expenses = math.max(activity.expenses, 0);
    final sum = income + expenses;
    final ratio = sum == 0 ? 0.0 : income / sum;
    final percentage = (ratio * 100).round();
    return Semantics(
      label: context.tr(
        'Income is $percentage% of recorded income and spending',
        'يشكّل الدخل $percentage% من مجموع الدخل والإنفاق المسجّلين',
      ),
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 53,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: ratio,
              strokeWidth: 5,
              backgroundColor: Colors.white.withValues(alpha: .27),
              color: Colors.white,
              strokeCap: StrokeCap.round,
            ),
            const Icon(Icons.swap_vert_rounded, color: Colors.white, size: 21),
          ],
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
    required this.line,
  });
  final LedgerSnapshot snapshot;
  final DateTime today;
  final bool compact, line;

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
    final grid = FlGridData(
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(
        color: scheme.outline.withValues(alpha: .20),
        strokeWidth: 1,
        dashArray: [3, 5],
      ),
    );
    final titles = FlTitlesData(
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
    );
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
                    child: line
                        ? LineChart(
                            LineChartData(
                              minY: min * 1.16 / divisor,
                              maxY: max * 1.16 / divisor,
                              borderData: FlBorderData(show: false),
                              gridData: grid,
                              titlesData: titles,
                              lineBarsData: [
                                for (final (color, amount) in [
                                  (gain, (CurrencyActivity row) => row.income),
                                  (
                                    spend,
                                    (CurrencyActivity row) => row.expenses,
                                  ),
                                ])
                                  LineChartBarData(
                                    spots: [
                                      for (final (index, row) in values.indexed)
                                        FlSpot(
                                          index.toDouble(),
                                          amount(row) / divisor,
                                        ),
                                    ],
                                    color: color,
                                    barWidth: 2.5,
                                    isCurved: true,
                                    preventCurveOverShooting: true,
                                    isStrokeCapRound: true,
                                    dotData: const FlDotData(show: false),
                                    belowBarData: BarAreaData(
                                      show: true,
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          color.withValues(alpha: .21),
                                          color.withValues(alpha: .02),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            duration: motion(context),
                          )
                        : BarChart(
                            BarChartData(
                              minY: min * 1.16 / divisor,
                              maxY: max * 1.16 / divisor,
                              borderData: FlBorderData(show: false),
                              gridData: grid,
                              titlesData: titles,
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
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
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
