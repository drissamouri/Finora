import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/budgeting.dart';
import '../../core/finora_data.dart';
import '../../core/money.dart';
import '../../core/repository.dart';

class DashboardPlans extends ConsumerWidget {
  const DashboardPlans({
    super.key,
    required this.snapshot,
    required this.summary,
    required this.today,
  });
  final LedgerSnapshot snapshot;
  final LedgerSummary summary;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recurring = ref.watch(recurringProvider).value;
    if (recurring == null || snapshot.accounts.isEmpty) {
      return const SizedBox.shrink();
    }
    final currency = snapshot.currency;
    final theme = Theme.of(context);
    final now = dayOnly(today);
    final locale = context.finoraDateLocale;
    final monthLabel = DateFormat.MMMM(locale).format(now);
    final dueDateLabel = DateFormat.MMMd(locale);
    final end = DateTime(now.year, now.month, now.day + 30);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    final eligible = {
      for (final account in snapshot.accounts)
        if (!account.archived && account.currency == currency) account.id,
    };
    final upcoming = [
      for (final rule in recurring.rules)
        if (rule.active &&
            rule.kind == EntryKind.expense &&
            eligible.contains(rule.accountId))
          for (final day in rule.schedule.between(now, end))
            if (!recurring.isPosted(rule, day))
              (
                title: rule.title,
                date: day,
                minor: rule.minor,
                category: rule.category ?? 'Uncategorized',
              ),
    ]..sort((a, b) => a.date.compareTo(b.date));
    final committed = <String, int>{};
    for (final payment in upcoming.where(
      (item) => !item.date.isAfter(monthEnd),
    )) {
      committed.update(
        payment.category,
        (sum) => sum + payment.minor,
        ifAbsent: () => payment.minor,
      );
    }
    final allocated = snapshot.goals
        .where((goal) => goal.currency == currency)
        .fold(0, (sum, goal) => sum + goal.allocated);
    final reserve =
        int.tryParse(snapshot.preferences['reserve.$currency'] ?? '0') ?? 0;
    final result = SafeToSpend.calculate(
      summary,
      snapshot.budgetsFor(now),
      committed,
      allocated,
      reserve,
    );

    return Column(
      children: [
        if (snapshot.preferences['showSafeToSpend'] != 'false')
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('Available to spend', 'المتاح للإنفاق'),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/settings'),
                      child: Text(context.tr('Set reserve', 'تعيين الاحتياطي')),
                    ),
                  ],
                ),
                Text(
                  formatMinor(result.available, currency),
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr(
                    'Estimate for $currency accounts for the rest of $monthLabel. '
                        'Cash minus remaining plans and upcoming bills, goal allocations, and your reserve.',
                    'تقدير لحسابات $currency لبقية شهر $monthLabel. '
                        'الرصيد النقدي مطروحًا منه الالتزامات المتبقية والفواتير المقبلة ومخصصات الأهداف والاحتياطي.',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Text(
                      context.tr(
                        'Plans and bills · ${formatMinor(result.planned, currency)}',
                        'الالتزامات والفواتير · ${formatMinor(result.planned, currency)}',
                      ),
                    ),
                    Text(
                      context.tr(
                        'Goal allocations · ${formatMinor(result.allocations, currency)}',
                        'مخصصات الأهداف · ${formatMinor(result.allocations, currency)}',
                      ),
                    ),
                    Text(
                      context.tr(
                        'Reserve · ${formatMinor(result.reserve, currency)}',
                        'الاحتياطي · ${formatMinor(result.reserve, currency)}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (upcoming.isNotEmpty &&
            snapshot.preferences['showUpcoming'] != 'false') ...[
          if (snapshot.preferences['showSafeToSpend'] != 'false')
            const SizedBox(height: 16),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(
                          'Upcoming payments · $currency accounts',
                          'الدفعات المقبلة · حسابات $currency',
                        ),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/calendar'),
                      child: Text(context.tr('Calendar', 'التقويم')),
                    ),
                  ],
                ),
                for (final item in upcoming.take(5))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.title),
                    subtitle: Text(dueDateLabel.format(item.date)),
                    leading: const Icon(Icons.event_outlined),
                    trailing: Text(formatMinor(item.minor, currency)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
