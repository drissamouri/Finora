import 'dart:math' as math;

import 'finora_data.dart';

class SafeToSpend {
  const SafeToSpend(
    this.cash,
    this.planned,
    this.committed,
    this.allocations,
    this.reserve,
  );
  final int cash, planned, committed, allocations, reserve;

  int get available => math.max(0, cash - planned - allocations - reserve);

  static SafeToSpend calculate(
    LedgerSummary summary,
    Iterable<LedgerBudget> budgets,
    Map<String, int> committedByCategory,
    int allocations,
    int reserve,
  ) {
    final overall = budgets
        .where((item) => item.category == overallCategory)
        .firstOrNull;
    final committed = committedByCategory.values.fold(
      0,
      (sum, amount) => sum + amount,
    );
    final int planned;
    if (overall != null) {
      planned = math.max(committed, overall.limit - summary.expenses);
    } else {
      final categories = {
        for (final item in budgets)
          item.category: math.max(
            0,
            item.limit - (summary.byCategory[item.category] ?? 0),
          ),
      };
      planned = {...categories.keys, ...committedByCategory.keys}.fold(
        0,
        (sum, name) =>
            sum +
            math.max(categories[name] ?? 0, committedByCategory[name] ?? 0),
      );
    }
    return SafeToSpend(summary.cash, planned, committed, allocations, reserve);
  }
}
