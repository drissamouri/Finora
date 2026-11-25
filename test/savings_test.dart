import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/planning.dart';
import 'package:glassledger/core/savings.dart';

void main() {
  test('monthly contributions start one period after the simulation date', () {
    final points = projectSavings(
      from: DateTime(2028, 1, 31),
      initial: 1000,
      target: 7000,
      contribution: 2000,
      annualRateBps: 0,
      cadence: Cadence.monthly,
    );
    expect(points.map((item) => item.balance), [1000, 3000, 5000, 7000]);
    expect(dateKey(points.last.date), '2028-04-30');
  });
}
