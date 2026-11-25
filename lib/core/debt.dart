import 'dart:math' as math;

import 'planning.dart';

enum DebtStrategy {
  avalanche('Avalanche · highest APR first'),
  snowball('Snowball · smallest balance first'),
  custom('Custom · order shown');

  const DebtStrategy(this.label);
  final String label;
}

class DebtInput {
  const DebtInput(this.name, this.principal, this.aprBps, this.minimum);
  final String name;
  final int principal, aprBps, minimum;
}

class DebtProjection {
  const DebtProjection(this.months, this.interest, this.remaining);
  final int months, interest, remaining;
}

DebtProjection simulateDebt(
  List<DebtInput> debts,
  int extra,
  DebtStrategy strategy,
) {
  final balances = [for (final debt in debts) debt.principal];
  final paymentBudget = debts.fold(
    extra,
    (total, debt) => total + debt.minimum,
  );
  var totalInterest = 0;
  var months = 0;
  while (balances.any((value) => value > 0) && months < 600) {
    months++;
    var available = paymentBudget;
    for (final (i, debt) in debts.indexed) {
      final interest = roundedRatio(balances[i], debt.aprBps, 120000);
      balances[i] += interest;
      totalInterest += interest;
      final payment = math.min(balances[i], debt.minimum);
      balances[i] -= payment;
      available -= payment;
    }
    final order = [
      for (var i = 0; i < debts.length; i++)
        if (balances[i] > 0) i,
    ];
    if (strategy == DebtStrategy.avalanche) {
      order.sort((a, b) => debts[b].aprBps.compareTo(debts[a].aprBps));
    } else if (strategy == DebtStrategy.snowball) {
      order.sort((a, b) => balances[a].compareTo(balances[b]));
    }
    for (final i in order) {
      final payment = math.min(balances[i], available);
      balances[i] -= payment;
      available -= payment;
      if (available == 0) break;
    }
    final remaining = balances.fold(0, (total, balance) => total + balance);
    if (remaining == 0 || paymentBudget == 0) {
      return DebtProjection(months, totalInterest, remaining);
    }
    if (remaining > 900000000000000000) {
      return DebtProjection(months, totalInterest, remaining);
    }
  }
  return DebtProjection(
    months,
    totalInterest,
    balances.fold(0, (total, balance) => total + balance),
  );
}
