import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/debt.dart';

void main() {
  test(
    'zero-interest repayment pays the balance without charging interest',
    () {
      final result = simulateDebt(
        [const DebtInput('Loan', 100000, 0, 25000)],
        0,
        DebtStrategy.avalanche,
      );
      expect(result.months, 4);
      expect(result.interest, 0);
      expect(result.remaining, 0);
    },
  );

  test('monthly debt interest accrues on opening principal', () {
    final result = simulateDebt(
      [const DebtInput('Loan', 10000, 1200, 10000)],
      100,
      DebtStrategy.avalanche,
    );
    expect(result.months, 1);
    expect(result.interest, 100);
  });

  test('avalanche pays the higher-rate balance before the smaller balance', () {
    const debts = [
      DebtInput('Small', 20000, 100, 1000),
      DebtInput('High APR', 80000, 2100, 1000),
    ];
    final avalanche = simulateDebt(debts, 8000, DebtStrategy.avalanche);
    final snowball = simulateDebt(debts, 8000, DebtStrategy.snowball);
    expect(avalanche.interest, lessThan(snowball.interest));
  });
}
