import 'dart:math' as math;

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
  DateTime asOf,
) {
  final accounts = {
    for (final item in ledger.accounts)
      if (!item.archived) item.id: item,
  };
  final now = dayOnly(asOf);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  DateTime horizon(int months) => DateTime(
    now.year,
    now.month + months,
    math.min(now.day, DateTime(now.year, now.month + months + 1, 0).day),
  );
  final dates = <(ScheduledRule, DateTime)>[
    for (final rule in schedules.rules)
      if (rule.active &&
          accounts.containsKey(rule.accountId) &&
          (rule.destinationId == null ||
              accounts.containsKey(rule.destinationId)))
        for (final date in rule.schedule.between(tomorrow, horizon(12)))
          if (!schedules.isPosted(rule, date)) (rule, date),
  ]..sort(compareScheduledOccurrences);
  final balances = accountBalances(ledger.accounts, ledger.entries, now);
  final targets = {for (final goal in ledger.goals) goal.id: goal.target};
  final goalAccounts = {
    for (final rule in schedules.rules)
      if (rule.goalId != null) rule.destinationId,
  };
  final rates = ledger.rates;
  var saved = BigInt.zero, funded = BigInt.zero;
  var hasRate = true;
  var index = 0;
  final results = <SavingsProjection>[];

  BigInt convert(BigInt amount, String currency) {
    final converted = rates.convert(amount, currency, ledger.currency, now);
    if (converted == null) hasRate = false;
    return converted ?? BigInt.zero;
  }

  for (final months in savingsHorizons) {
    final through = horizon(months);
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
    final unspent = saved - funded;
    final limit = BigInt.from(maxMinor);
    results.add(
      SavingsProjection(
        months,
        hasRate && saved.abs() <= limit ? saved.toInt() : null,
        hasRate && unspent.abs() <= limit ? unspent.toInt() : null,
      ),
    );
  }
  return results;
}
