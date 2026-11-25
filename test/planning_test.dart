import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/planning.dart';

void main() {
  test('monthly schedule preserves its 31st anchor across leap February', () {
    final schedule = Schedule(DateTime(2028, 1, 31), Cadence.monthly);
    expect(
      schedule
          .between(DateTime(2028, 2, 1), DateTime(2028, 4, 30))
          .map(dateKey),
      ['2028-02-29', '2028-03-31', '2028-04-30'],
    );
  });

  test('custom daily schedules include the end day and never exceed it', () {
    final schedule = Schedule(
      DateTime(2026, 1, 1),
      Cadence.custom,
      interval: 3,
      until: DateTime(2026, 1, 7),
    );
    expect(
      schedule.between(DateTime(2026, 1, 2), DateTime(2026, 2)).map(dateKey),
      ['2026-01-04', '2026-01-07'],
    );
  });

  test('a forecast accounts for external cash flow and keeps goal allocations virtual', () {
    final results = ForecastInput(
      cash: 400000,
      netWorth: 500000,
      income: 300000,
      expenses: 200000,
      monthlyAllocation: 30000,
      months: 3,
    ).project();
    expect(results.last.cash, 700000);
    expect(results.last.netWorth, 800000);
    expect(results.last.allocated, 90000);
  });

  test('projected principal payment reduces the cash and debt equally', () {
    final end = ForecastInput(
      cash: 100000,
      netWorth: 50000,
      income: 0,
      expenses: 0,
      debt: 50000,
      principal: 25000,
      months: 1,
    ).project().last;
    expect(end.cash, 75000);
    expect(end.netWorth, 50000);
    expect(end.debt, 25000);
  });
}
