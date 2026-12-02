import 'currency_reporting.dart';
import 'finora_data.dart';
import 'money.dart';
import 'recurring_repository.dart';
import 'repository.dart';

const savingsHorizons = [1, 3, 6, 12];

class SavingsProjection {
  const SavingsProjection(this.months, this.saved, this.unspent);
  final int months;
  final int? saved, unspent;
}

/// Totals for the next complete calendar months, starting next month.
List<SavingsProjection> projectSavings(
  LedgerSnapshot ledger,
  RecurringState schedules,
  DateTime asOf, {
  List<int> months = savingsHorizons,
}) {
  final ordered = months.toSet().toList()..sort();
  final amounts = _projectThroughDates(ledger, schedules, asOf, [
    for (final month in ordered) savingsProjectionDate(asOf, month),
  ], reportFrom: DateTime(asOf.year, asOf.month + 1));
  final byMonth = {
    for (final (index, amount) in amounts.indexed)
      ordered[index]: SavingsProjection(
        ordered[index],
        amount.saved,
        amount.unspent,
      ),
  };
  return [for (final month in months) byMonth[month]!];
}

DateTime savingsProjectionDate(DateTime asOf, int months) =>
    DateTime(asOf.year, asOf.month + months + 1, 0);

/// Month-end balances in each account's own currency.
Map<String, int?> projectMonthEndBalances(
  LedgerSnapshot snapshot,
  RecurringState schedules,
  DateTime asOf,
) {
  final end = savingsProjectionDate(asOf, 0);
  final balances = _projectThroughDates(snapshot, schedules, asOf, [
    end,
  ], includeDatedEntries: true).single.balances;
  return balances.map((id, balance) => MapEntry(id, _reportable(balance)));
}

int? projectMonthUnspent(
  LedgerSnapshot ledger,
  RecurringState schedules,
  DateTime asOf,
) {
  final today = dayOnly(asOf);
  final start = monthOnly(today);
  final end = DateTime(today.year, today.month + 1, 0);
  final rates = ledger.rates;
  final (activity, _) = currencyActivity(
    ledger.accounts,
    ledger.entries,
    currency: ledger.currency,
    rates: rates,
    start: start,
    through: today,
  );
  final future = _projectThroughDates(ledger, schedules, today, [
    end,
  ]).single.unspent;
  if (activity == null || future == null) return null;

  final goalAccounts = _goalAccountIds(schedules);
  final fundedGoals = {
    for (final rule in schedules.rules)
      if (rule.goalId != null) rule.goalId,
  };
  final manualCurrencies = {
    for (final goal in ledger.goals)
      if (!fundedGoals.contains(goal.id)) goal.id: goal.currency,
  };
  final currencies = {
    for (final account in ledger.accounts) account.id: account.currency,
  };
  var funded = BigInt.zero;
  for (final entry in ledger.entries) {
    final date = dayOnly(entry.date);
    if (date.isBefore(start) || date.isAfter(today)) continue;
    for (final (id, change) in [
      (entry.accountId, entry.sourceChange),
      (entry.destinationId, entry.destinationChange),
    ]) {
      final currency = currencies[id];
      if (currency == null || !goalAccounts.contains(id)) continue;
      final amount = rates.convert(
        BigInt.from(change),
        currency,
        ledger.currency,
        date,
      );
      if (amount == null) return null;
      funded += amount;
    }
  }
  for (final contribution in ledger.contributions) {
    final currency = manualCurrencies[contribution.goalId];
    if (currency == null) continue;
    final date = DateTime.parse(contribution.postedOn);
    if (date.isBefore(start) || date.isAfter(today)) continue;
    final amount = rates.convert(
      BigInt.from(contribution.minor),
      currency,
      ledger.currency,
      date,
    );
    if (amount == null) return null;
    funded += amount;
  }
  return _reportable(
    BigInt.from(activity.cashFlow) + BigInt.from(future) - funded,
  );
}

typedef _Projection = ({
  int? saved,
  int? unspent,
  Map<String, BigInt> balances,
});

Iterable<_Projection> _projectThroughDates(
  LedgerSnapshot ledger,
  RecurringState schedules,
  DateTime asOf,
  List<DateTime> checkpoints, {
  DateTime? reportFrom,
  bool includeDatedEntries = false,
}) sync* {
  if (checkpoints.isEmpty) return;
  final accounts = {
    for (final item in ledger.accounts)
      if (!item.archived) item.id: item,
  };
  final now = dayOnly(asOf);
  final firstReportDay = reportFrom ?? now;
  final dates = <(ScheduledRule, DateTime)>[
    for (final rule in schedules.rules)
      if (rule.active &&
          accounts.containsKey(rule.accountId) &&
          (rule.destinationId == null ||
              accounts.containsKey(rule.destinationId)))
        for (final date in rule.schedule.between(now, checkpoints.last))
          if (!schedules.isPosted(rule, date)) (rule, date),
  ]..sort(compareScheduledOccurrences);
  final balances = accountBalances(ledger.accounts, ledger.entries, now);
  final futureEntries = includeDatedEntries
      ? (ledger.entries
            .where((entry) => dayOnly(entry.date).isAfter(now))
            .toList()
          ..sort((left, right) => left.date.compareTo(right.date)))
      : const <Entry>[];
  var entryIndex = 0;

  void applyDatedEntries(DateTime through) {
    while (entryIndex < futureEntries.length &&
        !dayOnly(futureEntries[entryIndex].date).isAfter(through)) {
      final entry = futureEntries[entryIndex++];
      for (final (id, change) in [
        (entry.accountId, entry.sourceChange),
        (entry.destinationId, entry.destinationChange),
      ]) {
        if (id != null && balances.containsKey(id)) {
          balances.update(id, (amount) => amount + BigInt.from(change));
        }
      }
    }
  }

  final targets = {for (final goal in ledger.goals) goal.id: goal.target};
  final goalAccounts = _goalAccountIds(schedules);
  final rates = ledger.rates;
  BigInt? saved = BigInt.zero, funded = BigInt.zero;
  var index = 0;

  BigInt? addConverted(BigInt? total, BigInt amount, String currency) {
    if (total == null) return null;
    final converted = rates.convert(amount, currency, ledger.currency, now);
    return converted == null ? null : total + converted;
  }

  for (final through in checkpoints) {
    while (index < dates.length && !dates[index].$2.isAfter(through)) {
      final (rule, date) = dates[index++];
      applyDatedEntries(date);
      final account = accounts[rule.accountId]!;
      var amount = BigInt.from(rule.minor);
      final goalId = rule.goalId;
      if (goalId != null) {
        final reserved = balances[rule.destinationId] ?? BigInt.zero;
        final outstanding =
            BigInt.from(targets[goalId] ?? 0) -
            (reserved.isNegative ? BigInt.zero : reserved);
        if (outstanding < amount) amount = outstanding;
        if (amount <= BigInt.zero || balances[account.id]! < amount) continue;
      }
      final change = rule.kind == EntryKind.income ? amount : -amount;
      balances.update(account.id, (balance) => balance + change);
      final destination = rule.destinationId;
      final received = rule.destinationMinor == null
          ? amount
          : BigInt.from(rule.destinationMinor!);
      if (destination != null) {
        balances.update(destination, (balance) => balance + received);
      }

      // Pending transactions before the reporting period affect opening balances.
      if (includeDatedEntries || date.isBefore(firstReportDay)) continue;
      if (goalAccounts.contains(account.id)) {
        funded = addConverted(funded, change, account.currency);
      }
      if (destination == null) {
        saved = addConverted(saved, change, account.currency);
      } else if (goalAccounts.contains(destination)) {
        funded = addConverted(
          funded,
          received,
          accounts[destination]!.currency,
        );
      }
    }
    applyDatedEntries(through);
    yield (
      saved: saved == null ? null : _reportable(saved),
      unspent: saved == null || funded == null
          ? null
          : _reportable(saved - funded),
      balances: includeDatedEntries ? Map.unmodifiable(balances) : const {},
    );
  }
}

Set<String> _goalAccountIds(RecurringState schedules) => {
  for (final rule in schedules.rules)
    if (rule.goalId != null && rule.destinationId != null) rule.destinationId!,
};

int? _reportable(BigInt amount) =>
    amount.abs() <= BigInt.from(maxMinor) ? amount.toInt() : null;
