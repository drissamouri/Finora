import 'money.dart';

const overallCategory = 'Overall spending';

enum AccountKind {
  cash('Cash wallet'),
  checking('Checking'),
  savings('Savings'),
  creditCard('Credit card'),
  loan('Loan'),
  investment('Investment'),
  asset('Other asset'),
  liability('Other liability');

  const AccountKind(this.label);
  final String label;
  bool get isLiability =>
      this == creditCard || this == loan || this == liability;
  bool get isCash => this == cash || this == checking || this == savings;
}

enum EntryKind {
  income('Income'),
  expense('Expense'),
  transfer('Transfer'),
  refund('Refund'),
  adjustment('Balance adjustment'),
  debtPayment('Debt principal'),
  interest('Interest charge'),
  savingsAllocation('Savings allocation');

  const EntryKind(this.label);
  final String label;
  bool get requiresDestination => this == transfer || this == debtPayment;
  bool get acceptsDestination =>
      requiresDestination || this == savingsAllocation;
  bool get affectsSpending =>
      this == expense || this == interest || this == refund;
}

class LedgerAccount {
  const LedgerAccount(
    this.id,
    this.name,
    this.currency,
    this.kind,
    this.opening, {
    this.archived = false,
    this.notes = '',
    this.openedOn,
  });
  final String id, name, currency, notes;
  final DateTime? openedOn;
  final AccountKind kind;
  final int opening;
  final bool archived;
}

class Split {
  const Split(this.category, this.minor);
  final String category;
  final int minor;
}

class Entry {
  const Entry({
    required this.id,
    required this.accountId,
    required this.kind,
    required this.minor,
    required this.date,
    required this.title,
    this.destinationId,
    this.destinationMinor,
    this.category,
    this.notes = '',
    this.splits = const [],
    this.goalFunding = false,
  });
  final String id, accountId, title, notes;
  final EntryKind kind;
  final int minor;
  final int? destinationMinor;
  final DateTime date;
  final String? destinationId, category;
  final List<Split> splits;
  final bool goalFunding;

  int get sourceChange => switch (kind) {
    EntryKind.income || EntryKind.refund || EntryKind.adjustment => minor,
    EntryKind.savingsAllocation when destinationId == null => 0,
    _ => -minor,
  };
  int get destinationChange => destinationMinor ?? -sourceChange;
}

bool validDestinationMinor(
  EntryKind kind,
  String from,
  String? to,
  int? received,
) {
  if (to == null || from == to) return received == null;
  return kind == EntryKind.transfer &&
      received != null &&
      received > 0 &&
      validMinor(received);
}

DateTime dayOnly(DateTime instant) =>
    DateTime(instant.year, instant.month, instant.day);
DateTime monthOnly(DateTime instant) => DateTime(instant.year, instant.month);
String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String monthKey(DateTime date) => dateKey(monthOnly(date));

(String, String, EntryKind, int, String) entryFingerprint(Entry entry) => (
  entry.accountId,
  dateKey(entry.date),
  entry.kind,
  entry.minor,
  entry.title.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase(),
);

Map<String, DateTime> openingDates(
  Iterable<LedgerAccount> accounts,
  Iterable<Entry> entries,
) {
  final dates = {
    for (final account in accounts)
      if (account.openedOn != null) account.id: dayOnly(account.openedOn!),
  };
  for (final entry in entries) {
    final date = dayOnly(entry.date);
    for (final id in [entry.accountId, entry.destinationId]) {
      final opening = dates[id];
      if (id != null && opening != null && date.isBefore(opening)) {
        dates[id] = date;
      }
    }
  }
  return dates;
}

/// Account balances in their respective native minor units.
Map<String, BigInt> accountBalances(
  Iterable<LedgerAccount> accounts,
  Iterable<Entry> entries,
  DateTime? through,
) {
  final cutoff = through == null ? null : dayOnly(through);
  final dates = cutoff == null
      ? const <String, DateTime>{}
      : openingDates(accounts, entries);
  final balances = {
    for (final account in accounts)
      account.id: cutoff != null && dates[account.id]?.isAfter(cutoff) == true
          ? BigInt.zero
          : BigInt.from(account.opening),
  };
  for (final entry in entries) {
    if (cutoff != null && dayOnly(entry.date).isAfter(cutoff)) continue;
    if (balances.containsKey(entry.accountId)) {
      balances[entry.accountId] =
          balances[entry.accountId]! + BigInt.from(entry.sourceChange);
    }
    final destination = entry.destinationId;
    if (destination != null && balances.containsKey(destination)) {
      balances[destination] =
          balances[destination]! + BigInt.from(entry.destinationChange);
    }
  }
  return balances;
}

class LedgerSummary {
  LedgerSummary._({
    required this.balances,
    required this.byCategory,
    required this.cash,
    required this.savings,
    required this.assets,
    required this.liabilities,
    required this.income,
    required this.expenses,
  });
  final Map<String, int> balances, byCategory;
  final int cash, savings, assets, liabilities, income, expenses;
  int get netWorth => assets - liabilities;
  int get cashFlow => income - expenses;
  double? get savingsRate => income == 0 ? null : cashFlow / income;

  static LedgerSummary calculate(
    Iterable<LedgerAccount> accounts,
    Iterable<Entry> entries, {
    required String currency,
    required DateTime month,
    DateTime? through,
    DateTime? rangeStart,
    DateTime? rangeEnd,
  }) {
    final reporting = {
      for (final account in accounts)
        if (account.currency == currency) account.id: account,
    };
    final cutoff = through == null ? null : dayOnly(through);
    final balances = accountBalances(
      reporting.values,
      entries,
      cutoff,
    ).map((id, balance) => MapEntry(id, balance.toInt()));
    final categories = <String, int>{};
    final start = rangeStart ?? monthOnly(month);
    final end = rangeEnd ?? DateTime(month.year, month.month + 1);
    var income = 0;
    var expenses = 0;

    for (final entry in entries) {
      if (!reporting.containsKey(entry.accountId)) continue;
      final day = dayOnly(entry.date);
      if (cutoff != null && day.isAfter(cutoff)) continue;
      if (day.isBefore(start) || !day.isBefore(end)) continue;
      if (entry.kind == EntryKind.income) income += entry.minor;
      if (!entry.kind.affectsSpending) continue;
      final sign = entry.kind == EntryKind.refund ? -1 : 1;
      expenses += sign * entry.minor;
      final splits = entry.splits.isEmpty
          ? [Split(entry.category ?? 'Uncategorized', entry.minor)]
          : entry.splits;
      for (final split in splits) {
        categories.update(
          split.category,
          (total) => total + sign * split.minor,
          ifAbsent: () => sign * split.minor,
        );
      }
    }

    var cash = 0;
    var savings = 0;
    var assets = 0;
    var liabilities = 0;
    for (final item in balances.entries) {
      final account = reporting[item.key]!;
      final balance = item.value;
      if (account.kind.isCash) cash += balance;
      if (account.kind == AccountKind.savings) savings += balance;
      if (balance >= 0) {
        assets += balance;
      } else {
        liabilities -= balance;
      }
    }
    return LedgerSummary._(
      balances: Map.unmodifiable(balances),
      byCategory: Map.unmodifiable(categories),
      cash: cash,
      savings: savings,
      assets: assets,
      liabilities: liabilities,
      income: income,
      expenses: expenses,
    );
  }
}

class BudgetResult {
  const BudgetResult(this.limit, this.actual);
  final int limit, actual;
  int get remaining => limit - actual;
  double get utilization => limit == 0 ? 0 : actual / limit;
}

class LedgerBudget {
  const LedgerBudget(this.currency, this.category, this.month, this.limit);
  final String currency, category;
  final DateTime month;
  final int limit;
}

class LedgerGoal {
  const LedgerGoal(
    this.id,
    this.name,
    this.currency,
    this.target,
    this.allocated,
    this.due, {
    this.savingsAccountId,
  });
  final String id, name, currency;
  final String? savingsAccountId;
  final int target, allocated;
  final DateTime? due;
  int get remaining => (target - allocated).clamp(0, target);
  double get progress => allocated / target;

  int? requiredWeekly(DateTime now) {
    if (due == null || remaining == 0) return null;
    final days = DateTime.utc(
      due!.year,
      due!.month,
      due!.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return days <= 0 ? null : (remaining * 7 + days - 1) ~/ days;
  }
}
