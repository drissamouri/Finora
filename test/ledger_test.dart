import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/money.dart';

void main() {
  final date = DateTime(2026, 11, 15);
  final accounts = [
    const LedgerAccount(
      'checking',
      'Checking',
      'MAD',
      AccountKind.checking,
      500000,
    ),
    const LedgerAccount('savings', 'Savings', 'MAD', AccountKind.savings, 0),
    const LedgerAccount('loan', 'Loan', 'MAD', AccountKind.loan, -100000),
  ];

  Entry entry(
    EntryKind kind,
    int amount, {
    String? to,
    String? category,
    List<Split> splits = const [],
  }) => Entry(
    id: kind.name,
    accountId: 'checking',
    kind: kind,
    minor: amount,
    date: date,
    title: kind.label,
    destinationId: to,
    category: category,
    splits: splits,
  );

  test(
    'exact parsing handles currency minor units and rejects excess precision',
    () {
      expect(parseMinor('5 000,01', 'MAD'), 500001);
      expect(parseMinor('-18.50', 'USD'), -1850);
      expect(parseMinor('50', 'JPY'), 50);
      expect(parseMinor('1.251', 'KWD'), 1251);
      expect(() => parseMinor('4.551', 'USD'), throwsFormatException);
      expect(
        () => parseMinor('9007199254740992', 'JPY'),
        throwsFormatException,
      );
    },
  );

  test(
    'salary, grocery expense, and owned transfer match the acceptance totals',
    () {
      final ledger = LedgerSummary.calculate(
        accounts,
        [
          entry(EntryKind.income, 300000),
          entry(EntryKind.expense, 8000, category: 'Groceries'),
          entry(EntryKind.transfer, 50000, to: 'savings'),
        ],
        currency: 'MAD',
        month: date,
      );
      expect(ledger.cash, 792000);
      expect(ledger.balances['checking'], 742000);
      expect(ledger.balances['savings'], 50000);
      expect(ledger.income, 300000);
      expect(ledger.expenses, 8000);
      expect(ledger.cashFlow, 292000);
      expect(ledger.netWorth, 692000);
      final budget = BudgetResult(30000, ledger.byCategory['Groceries']!);
      expect(budget.remaining, 22000);
      expect(budget.utilization, closeTo(.2666667, .000001));
    },
  );

  test(
    'principal and internal savings preserve net worth, interest is spending',
    () {
      final ledger = LedgerSummary.calculate(
        accounts,
        [
          entry(EntryKind.debtPayment, 10000, to: 'loan'),
          entry(EntryKind.interest, 1500, category: 'Interest'),
          entry(EntryKind.savingsAllocation, 25000, to: 'savings'),
          entry(EntryKind.savingsAllocation, 900, category: 'Virtual goal'),
        ],
        currency: 'MAD',
        month: date,
      );
      expect(ledger.balances['loan'], -90000);
      expect(ledger.netWorth, 398500);
      expect(ledger.expenses, 1500);
      expect(ledger.income, 0);
    },
  );

  test('splits affect categories once and refunds offset spending', () {
    final ledger = LedgerSummary.calculate(
      accounts,
      [
        entry(
          EntryKind.expense,
          8000,
          splits: const [Split('Groceries', 6000), Split('Household', 2000)],
        ),
        entry(EntryKind.refund, 1000, category: 'Groceries'),
        entry(EntryKind.adjustment, -700),
      ],
      currency: 'MAD',
      month: date,
    );
    expect(ledger.expenses, 7000);
    expect(ledger.byCategory, {'Groceries': 5000, 'Household': 2000});
    expect(ledger.balances['checking'], 492300);
  });

  test(
    'forecasts exclude future ledger entries and keep currencies separate',
    () {
      final ledger = LedgerSummary.calculate(
        [
          ...accounts,
          const LedgerAccount('euro', 'Euros', 'EUR', AccountKind.cash, 100),
        ],
        [
          Entry(
            id: 'future',
            accountId: 'checking',
            kind: EntryKind.income,
            minor: 100,
            date: DateTime(2026, 12, 1),
            title: 'Future salary',
          ),
        ],
        currency: 'MAD',
        month: date,
        through: date,
      );
      expect(ledger.cash, 500000);
      expect(ledger.balances.containsKey('euro'), isFalse);
      expect(ledger.income, 0);
    },
  );
}
