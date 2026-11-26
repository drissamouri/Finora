import 'dart:math' as math;

import 'currency_reporting.dart';
import 'ledger.dart';
import 'money.dart';
import 'recurring_repository.dart';
import 'repository.dart';

const savingsHorizons = [1, 3, 6, 12];

class SavingsProjection {
  const SavingsProjection(this.months, this.saved, this.unspent);
  final int months;
  final int? saved, unspent;
}

List<SavingsProjection> projectSavings(
  LedgerSnapshot ledger,
  RecurringState schedules,
  DateTime asOf, {
  List<int> months = savingsHorizons,
}) {
  final ordered = months.toSet().toList()..sort();
  final amounts = _projectThroughDates(ledger, schedules, asOf, [
    for (final month in ordered) savingsProjectionDate(asOf, month),
  ]);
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

DateTime savingsProjectionDate(DateTime start, int months) => DateTime(
  start.year,
  start.month + months,
  math.min(start.day, DateTime(start.year, start.month + months + 1, 0).day),
);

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
  ], includeToday: true).single.unspent;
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

typedef _SavingsAmounts = ({int? saved, int? unspent});

Iterable<_SavingsAmounts> _projectThroughDates(
  LedgerSnapshot ledger,
  RecurringState schedules,
  DateTime asOf,
  List<DateTime> checkpoints, {
  bool includeToday = false,
}) sync* {
  if (checkpoints.isEmpty) return;
  final accounts = {
    for (final item in ledger.accounts)
      if (!item.archived) item.id: item,
  };
  final now = dayOnly(asOf);
  final start = includeToday ? now : DateTime(now.year, now.month, now.day + 1);
  final dates = <(ScheduledRule, DateTime)>[
    for (final rule in schedules.rules)
      if (rule.active &&
          accounts.containsKey(rule.accountId) &&
          (rule.destinationId == null ||
              accounts.containsKey(rule.destinationId)))
        for (final date in rule.schedule.between(start, checkpoints.last))
          if (!schedules.isPosted(rule, date)) (rule, date),
  ]..sort(compareScheduledOccurrences);
  final balances = accountBalances(ledger.accounts, ledger.entries, now);
  final targets = {for (final goal in ledger.goals) goal.id: goal.target};
  final goalAccounts = _goalAccountIds(schedules);
  final rates = ledger.rates;
  var saved = BigInt.zero, funded = BigInt.zero;
  var hasRate = true;
  var index = 0;

  BigInt convert(BigInt amount, String currency) {
    final converted = rates.convert(amount, currency, ledger.currency, now);
    if (converted == null) hasRate = false;
    return converted ?? BigInt.zero;
  }

  for (final through in checkpoints) {
    while (index < dates.length && !dates[index].$2.isAfter(through)) {
      final (rule, _) = dates[index++];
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
      if (goalAccounts.contains(account.id)) {
        funded += convert(change, account.currency);
      }
      if (rule.destinationId case final destination?) {
        final received = rule.destinationMinor == null
            ? amount
            : BigInt.from(rule.destinationMinor!);
        balances.update(destination, (balance) => balance + received);
        if (goalAccounts.contains(destination)) {
          funded += convert(received, accounts[destination]!.currency);
        }
      } else {
        saved += convert(change, account.currency);
      }
    }
    yield (
      saved: hasRate ? _reportable(saved) : null,
      unspent: hasRate ? _reportable(saved - funded) : null,
    );
  }
}

Set<String> _goalAccountIds(RecurringState schedules) => {
  for (final rule in schedules.rules)
    if (rule.goalId != null && rule.destinationId != null) rule.destinationId!,
};

int? _reportable(BigInt amount) =>
    amount.abs() <= BigInt.from(maxMinor) ? amount.toInt() : null;
