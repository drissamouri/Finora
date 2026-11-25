import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/currency_reporting.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/exchange_rates.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/repository.dart';

void main() {
  final may = DateTime(2025, 5);
  final through = DateTime(2025, 5, 31);

  test(
    'rates use newest eligible date in either direction and exact minor units',
    () {
      final rates = ExchangeRates([
        ExchangeRate('USD', 'JPY', DateTime(2025, 5, 2), '150.5'),
        ExchangeRate('JPY', 'USD', DateTime(2025, 5, 6), '0.008'),
      ]);

      expect(rates.convert(BigInt.from(100), 'USD', 'JPY', may), isNull);
      expect(
        rates.convert(BigInt.from(100), 'USD', 'JPY', DateTime(2025, 5, 2)),
        BigInt.from(151),
      );
      expect(
        rates.convert(BigInt.from(-100), 'USD', 'JPY', DateTime(2025, 5, 2)),
        BigInt.from(-151),
      );
      expect(
        rates.convert(BigInt.from(100), 'USD', 'JPY', through),
        BigInt.from(125),
      );
      expect(rates.convert(BigInt.from(10), 'JPY', 'KWD', through), isNull);
      expect(
        ExchangeRates([]).convert(BigInt.from(10), 'KWD', 'KWD', through),
        BigInt.from(10),
      );
      expect(() => ExchangeRate('USD', 'USD', may, '1'), throwsFormatException);
      for (final invalid in ['0', '-2', '1e3', '1.0000000000001', 'NaN']) {
        expect(
          () => ExchangeRate('USD', 'KWD', may, invalid),
          throwsFormatException,
        );
      }
    },
  );

  test('rounds balanced splits together and uses posting and closing rates separately', () {
    final report = calculateCurrencyReport(
      const [LedgerAccount('source', 'Cash', 'USD', AccountKind.cash, 1000)],
      [
        Entry(
          id: 'expense',
          accountId: 'source',
          kind: EntryKind.expense,
          minor: 2,
          date: may,
          title: 'Mixed purchase',
          splits: const [Split('A', 1), Split('B', 1)],
        ),
        Entry(
          id: 'refund',
          accountId: 'source',
          kind: EntryKind.refund,
          minor: 2,
          date: DateTime(2025, 5, 2),
          title: 'Refund',
          category: 'B',
        ),
      ],
      currency: 'JPY',
      rates: ExchangeRates([
        ExchangeRate('USD', 'JPY', may, '50'),
        ExchangeRate('USD', 'JPY', DateTime(2025, 5, 12), '100'),
      ]),
      start: may,
      through: through,
    );
    expect(report.activity!.byCategory, {'A': 1, 'B': -1});
    expect(report.activity!.expenses, 0);
    expect(report.balances!.netWorth, 1000);
  });

  test(
    'missing posting and closing rates keep affected totals unavailable',
    () {
      final report = calculateCurrencyReport(
        const [
          LedgerAccount('usd', 'US account', 'USD', AccountKind.cash, 1000),
          LedgerAccount('jpy', 'JP account', 'JPY', AccountKind.cash, 0),
        ],
        [
          Entry(
            id: 'spend',
            accountId: 'usd',
            kind: EntryKind.expense,
            minor: 5,
            date: may,
            title: 'Spend',
          ),
        ],
        currency: 'MAD',
        rates: ExchangeRates([ExchangeRate('USD', 'MAD', through, '9.5')]),
        start: may,
        through: through,
      );
      expect(report.activity, isNull);
      expect(report.activityIssue, contains('USD'));
      expect(report.activityIssue, contains('2025-05-01'));
      expect(report.balances!.netWorth, 9453);

      final missing = calculateCurrencyReport(
        const [LedgerAccount('jpy', 'JP account', 'JPY', AccountKind.cash, 10)],
        const [],
        currency: 'MAD',
        rates: ExchangeRates([]),
        start: may,
        through: through,
      );
      expect(missing.balances, isNull);
      expect(missing.balanceIssue, contains('JPY'));
      expect(missing.activity!.income, 0);
    },
  );

  test('a reporting value outside the supported range cannot wrap', () {
    final report = calculateCurrencyReport(
      const [
        LedgerAccount(
          'jpy',
          'JP account',
          'JPY',
          AccountKind.cash,
          9999999999999,
        ),
      ],
      const [],
      currency: 'KWD',
      rates: ExchangeRates([ExchangeRate('JPY', 'KWD', may, '999999999999')]),
      start: may,
      through: through,
    );
    expect(report.balances, isNull);
    expect(report.balanceIssue, contains('too large'));
  });

  test(
    'stored rates and actual transfer legs remain independent and auditable',
    () async {
      final db = LedgerDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repository = LedgerRepository(db);
      final source = await repository.addAccount(
        'Bank',
        'USD',
        AccountKind.checking,
        10000,
      );
      final destination = await repository.addAccount(
        'Yen',
        'JPY',
        AccountKind.checking,
        0,
      );
      await repository.saveExchangeRate(ExchangeRate('USD', 'JPY', may, '100'));
      await repository.saveExchangeRate(
        ExchangeRate('JPY', 'USD', may, '0.008'),
      );
      await repository.saveEntry(
        Entry(
          id: 'transfer',
          accountId: source,
          destinationId: destination,
          kind: EntryKind.transfer,
          minor: 5000,
          destinationMinor: 6000,
          date: may,
          title: 'Exchange',
        ),
      );
      final snapshot = await repository.watch().first;
      expect(snapshot.exchangeRates.single.rate, '0.008');
      expect(snapshot.entries.single.destinationMinor, 6000);
      expect(snapshot.summary(through, currency: 'USD').balances[source], 5000);
      expect(
        snapshot.summary(through, currency: 'JPY').balances[destination],
        6000,
      );
      final report = snapshot.currencyReport(through, currency: 'JPY');
      expect(report.activity!.income, 0);
      expect(report.activity!.expenses, 0);
      expect(report.balances!.netWorth, 12250);
      await repository.deleteExchangeRate(snapshot.exchangeRates.single);
      expect((await repository.watch().first).exchangeRates, isEmpty);
      expect(await db.select(db.auditEntries).get(), hasLength(3));
    },
  );
}
