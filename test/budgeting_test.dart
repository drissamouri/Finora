import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/budgeting.dart';
import 'package:glassledger/core/ledger.dart';

void main() {
  test(
    'safe-to-spend uses committed costs only once when a limit covers them',
    () {
      final day = DateTime(2026, 11, 15);
      final summary = LedgerSummary.calculate(
        [
          const LedgerAccount(
            'a',
            'Checking',
            'MAD',
            AccountKind.checking,
            500000,
          ),
        ],
        [],
        currency: 'MAD',
        month: day,
      );
      final result = SafeToSpend.calculate(
        summary,
        [LedgerBudget('MAD', 'Groceries', day, 30000)],
        {'Groceries': 8000, 'Transport': 2000},
        100000,
        50000,
      );
      expect(result.committed, 10000);
      expect(result.planned, 32000);
      expect(result.available, 318000);
    },
  );
}
