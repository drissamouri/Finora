import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/planning.dart';
import 'package:glassledger/core/recurring_repository.dart';
import 'package:glassledger/core/repository.dart';
import 'package:glassledger/core/savings_projection.dart';

void main() {
  test('month-end balances project each account in its own currency', () {
    final now = DateTime(2026, 11, 15);
    final snapshot = LedgerSnapshot(
      const [
        LedgerAccount('cash', 'Checking', 'MAD', AccountKind.checking, 100000),
        LedgerAccount('savings', 'Savings', 'EUR', AccountKind.savings, 30000),
      ],
      [
        Entry(
          id: 'recorded-future',
          accountId: 'cash',
          kind: EntryKind.expense,
          minor: 15000,
          date: DateTime(2026, 11, 20),
          title: 'Repairs',
        ),
        Entry(
          id: 'existing',
          accountId: 'cash',
          destinationId: 'savings',
          kind: EntryKind.transfer,
          minor: 10000,
          destinationMinor: 1000,
          date: now,
          title: 'Savings',
        ),
      ],
      const [],
      const [],
      const [],
      const {'currency': 'MAD'},
      const [],
    );
    final schedules = RecurringState([
      ScheduledRule(
        'scheduled',
        'Monthly transfer',
        'cash',
        EntryKind.transfer,
        20000,
        Schedule(DateTime(2026, 11, 27), Cadence.monthly),
        destinationId: 'savings',
        destinationMinor: 2000,
        autoPost: true,
      ),
      ScheduledRule(
        'next-month',
        'Income',
        'cash',
        EntryKind.income,
        1000000,
        Schedule(DateTime(2026, 12), Cadence.monthly),
      ),
    ], const {});
    expect(projectMonthEndBalances(snapshot, schedules, now), {
      'cash': 55000,
      'savings': 33000,
    });
  });

  test('month-end forecast combines recorded activity and due plans', () {
    final now = DateTime(2026, 11, 15);
    final snapshot = LedgerSnapshot(
      const [
        LedgerAccount('cash', 'Checking', 'MAD', AccountKind.checking, 0),
        LedgerAccount('goal', 'Trip', 'MAD', AccountKind.savings, 0),
      ],
      [
        Entry(
          id: 'pay',
          accountId: 'cash',
          kind: EntryKind.income,
          minor: 100000,
          date: now,
          title: 'Salary',
        ),
        Entry(
          id: 'food',
          accountId: 'cash',
          kind: EntryKind.expense,
          minor: 20000,
          date: now,
          title: 'Food',
        ),
        Entry(
          id: 'move',
          accountId: 'cash',
          destinationId: 'goal',
          kind: EntryKind.transfer,
          minor: 15000,
          date: now,
          title: 'Trip',
        ),
      ],
      const [],
      const [],
      const [
        LedgerGoal('trip', 'Trip', 'MAD', 100000, 15000, null),
        LedgerGoal('manual', 'Emergency fund', 'MAD', 100000, 2500, null),
      ],
      const {},
      [
        ContributionRow(
          id: 'reserve',
          goalId: 'manual',
          minor: 2500,
          postedOn: dateKey(now),
        ),
      ],
    );
    final schedules = RecurringState([
      ScheduledRule(
        'rent',
        'Rent',
        'cash',
        EntryKind.expense,
        25000,
        Schedule(DateTime(2026, 11, 27), Cadence.monthly),
      ),
      ScheduledRule(
        'gift',
        'Gift',
        'cash',
        EntryKind.income,
        10000,
        Schedule(DateTime(2026, 12, 1), Cadence.monthly),
      ),
      ScheduledRule(
        'trip',
        'Trip',
        'cash',
        EntryKind.transfer,
        5000,
        Schedule(DateTime(2026, 11, 22), Cadence.monthly),
        destinationId: 'goal',
        goalId: 'trip',
      ),
    ], {});
    expect(projectMonthUnspent(snapshot, schedules, now), 32500);
    final forecast = projectSavings(
      snapshot,
      schedules,
      now,
      months: [1, 2, 3],
    );
    expect(forecast.map((month) => month.saved), [-15000, -30000, -45000]);
    expect(forecast.last.unspent, -60000);
  });

  test('the next three calendar months include every month-end payment', () {
    final today = DateTime(2026, 2, 28);
    final snapshot = LedgerSnapshot(
      const [LedgerAccount('cash', 'Checking', 'MAD', AccountKind.checking, 0)],
      [
        Entry(
          id: 'february-pay',
          accountId: 'cash',
          kind: EntryKind.income,
          minor: 45000,
          date: today,
          title: 'February pay',
        ),
      ],
      const [],
      const [],
      const [],
      const {},
      const [],
    );
    final schedules = RecurringState(
      [
        ScheduledRule(
          'salary',
          'Salary',
          'cash',
          EntryKind.income,
          45000,
          Schedule(DateTime(2026, 1, 31), Cadence.monthly),
        ),
        ScheduledRule(
          'subscription',
          'Subscription',
          'cash',
          EntryKind.expense,
          5000,
          Schedule(DateTime(2026, 3, 31), Cadence.monthly),
          subscription: true,
        ),
      ],
      {('salary', '2026-02-28')},
    );

    final projection = projectSavings(
      snapshot,
      schedules,
      today,
      months: [1, 2, 3],
    );
    expect(projection.map((point) => point.saved), [40000, 80000, 120000]);
    expect(savingsProjectionDate(today, 3), DateTime(2026, 5, 31));
  });

  test(
    'remaining current-month plans affect future goal affordability only',
    () {
      final today = DateTime(2026, 12, 15);
      final payDate = DateTime(2026, 12, 20);
      final snapshot = LedgerSnapshot(
        const [
          LedgerAccount('cash', 'Checking', 'MAD', AccountKind.checking, 1000),
          LedgerAccount('goal', 'Trip', 'MAD', AccountKind.savings, 0),
        ],
        const [],
        const [],
        const [],
        const [LedgerGoal('trip', 'Trip', 'MAD', 2500, 0, null)],
        const {},
        const [],
      );
      final schedules = RecurringState([
        ScheduledRule(
          'pay',
          'One-time pay',
          'cash',
          EntryKind.income,
          1500,
          Schedule(payDate, Cadence.monthly, until: payDate),
        ),
        ScheduledRule(
          'trip',
          'Trip',
          'cash',
          EntryKind.transfer,
          2500,
          Schedule(DateTime(2027, 1, 2), Cadence.monthly),
          destinationId: 'goal',
          goalId: 'trip',
        ),
      ], {});

      final january = projectSavings(snapshot, schedules, today).first;
      expect(january.saved, 0);
      expect(january.unspent, -2500);
      expect(projectMonthUnspent(snapshot, schedules, today), 1500);
    },
  );

  test('a missing goal exchange rate does not hide before-goal savings', () {
    final today = DateTime(2026, 2, 15);
    final nextMonth = DateTime(2026, 3, 1);
    const snapshot = LedgerSnapshot(
      [
        LedgerAccount('cash', 'Checking', 'MAD', AccountKind.checking, 0),
        LedgerAccount('euro', 'Euro wallet', 'EUR', AccountKind.checking, 1000),
        LedgerAccount('goal', 'Trip', 'EUR', AccountKind.savings, 0),
      ],
      [],
      [],
      [],
      [LedgerGoal('trip', 'Trip', 'EUR', 1000, 0, null)],
      {},
      [],
    );
    final schedules = RecurringState([
      ScheduledRule(
        'pay',
        'Salary',
        'cash',
        EntryKind.income,
        2000,
        Schedule(nextMonth, Cadence.monthly),
      ),
      ScheduledRule(
        'trip',
        'Trip',
        'euro',
        EntryKind.transfer,
        1000,
        Schedule(nextMonth, Cadence.monthly),
        destinationId: 'goal',
        goalId: 'trip',
      ),
    ], {});

    final march = projectSavings(snapshot, schedules, today).first;
    expect(march.saved, 2000);
    expect(march.unspent, isNull);
  });

  test(
    'deleting a goal stops funding and keeps its savings transactions',
    () async {
      final ledger = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
      addTearDown(ledger.db.close);
      final schedules = RecurringRepository(ledger);
      final cash = await ledger.addAccount(
        'Checking',
        'MAD',
        AccountKind.checking,
        12000,
      );
      final date = dayOnly(DateTime.now());
      final goal = await schedules.saveFundedGoal(
        name: 'Trip',
        sourceId: cash,
        target: 10000,
        monthly: 5000,
        start: date,
      );
      await ledger.deleteGoal(goal);
      final snapshot = await ledger.read();
      expect(snapshot.goals, isEmpty);
      expect(snapshot.contributions, isEmpty);
      expect((await schedules.watch().first).rules, isEmpty);
      expect(snapshot.accounts, hasLength(2));
      expect(snapshot.entries.single.minor, 5000);
      expect(snapshot.entries.single.goalFunding, isFalse);
    },
  );

  test('deleting an account removes both transfer legs and retains the linked goal', () async {
    final ledger = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
    addTearDown(ledger.db.close);
    final schedules = RecurringRepository(ledger);
    final cash = await ledger.addAccount(
      'Checking',
      'MAD',
      AccountKind.checking,
      12000,
    );
    final date = dayOnly(DateTime.now());
    final goal = await schedules.saveFundedGoal(
      name: 'Trip',
      sourceId: cash,
      target: 10000,
      monthly: 5000,
      start: date,
    );
    final snapshots = await ledger.read();
    final savings = snapshots.accounts.singleWhere((item) => item.id != cash);
    await ledger.saveEntry(
      Entry(
        id: 'unrelated',
        accountId: savings.id,
        kind: EntryKind.income,
        minor: 2000,
        date: date,
        title: 'Gift',
      ),
    );
    await ledger.deleteAccount(cash);
    final snapshot = await ledger.read();
    expect(snapshot.accounts.single.id, savings.id);
    expect(snapshot.entries.single.id, 'unrelated');
    expect(snapshot.goals.single.id, goal);
    expect(snapshot.goals.single.allocated, 2000);
    expect((await schedules.watch().first).rules, isEmpty);
  });

  test('funded goals debit the selected account and projections cap contributions at the target', () async {
    final ledger = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
    addTearDown(ledger.db.close);
    final recurring = RecurringRepository(ledger);
    final account = await ledger.addAccount(
      'Checking',
      'MAD',
      AccountKind.checking,
      6000,
    );
    final date = dayOnly(DateTime.now());
    final nextMonth = DateTime(date.year, date.month + 1);
    final goalId = await recurring.saveFundedGoal(
      name: 'Trip',
      sourceId: account,
      target: 4000,
      monthly: 2500,
      start: date,
    );
    await recurring.saveMonthly(
      Entry(
        id: 'salary',
        accountId: account,
        kind: EntryKind.income,
        minor: 1000,
        date: nextMonth,
        title: 'Salary',
      ),
    );
    await recurring.save(
      ScheduledRule(
        'subscription',
        'Music',
        account,
        EntryKind.expense,
        200,
        Schedule(nextMonth, Cadence.monthly),
        subscription: true,
      ),
    );
    final snapshot = await ledger.read();
    final goalAccount = snapshot.accounts.singleWhere(
      (item) => item.id != account,
    );
    await recurring.save(
      ScheduledRule(
        'withdrawal',
        'One scheduled withdrawal',
        goalAccount.id,
        EntryKind.transfer,
        1000,
        Schedule(nextMonth, Cadence.monthly, until: nextMonth),
        destinationId: account,
      ),
    );
    expect(snapshot.goals.single.id, goalId);
    expect(snapshot.goals.single.allocated, 2500);
    expect(snapshot.summary(date).balances[account], 3500);
    expect(snapshot.entries.single.goalFunding, isTrue);
    expect(snapshot.summary(date).expenses, 0);
    await expectLater(
      ledger.deleteEntry(snapshot.entries.single),
      throwsArgumentError,
    );
    final projection = projectSavings(
      snapshot,
      await recurring.watch().first,
      date,
    );
    expect(projection.map((point) => point.months), [1, 3, 6, 12]);
    expect(projection.map((point) => point.saved), [800, 2400, 4800, 9600]);
    expect(projection.map((point) => point.unspent), [-700, 900, 3300, 8100]);
  });

  test('monthly transfers preserve both legs without reposting', () async {
    final ledger = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
    addTearDown(ledger.db.close);
    final recurring = RecurringRepository(ledger);
    final source = await ledger.addAccount(
      'Checking',
      'MAD',
      AccountKind.checking,
      50000,
    );
    final destination = await ledger.addAccount(
      'Savings',
      'EUR',
      AccountKind.savings,
      0,
    );
    final today = dayOnly(DateTime.now());
    final start = DateTime(today.year, today.month - 1, 1);
    await recurring.saveMonthly(
      Entry(
        id: 'first',
        accountId: source,
        destinationId: destination,
        kind: EntryKind.transfer,
        minor: 11000,
        destinationMinor: 1000,
        date: start,
        title: 'Monthly transfer',
        notes: 'Save in euros',
      ),
    );
    await Future.wait([recurring.postDue(today), recurring.postDue(today)]);
    final rows = (await ledger.watch().first).entries;
    expect(rows, hasLength(2));
    expect(rows.map((row) => row.destinationMinor), everyElement(1000));
    expect(rows.map((row) => row.notes), everyElement('Save in euros'));
  });

  test(
    'repeated and concurrent posting leaves one ledger entry for an occurrence',
    () async {
      final ledger = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
      addTearDown(ledger.db.close);
      final account = await ledger.addAccount(
        'Checking',
        'MAD',
        AccountKind.checking,
        20000,
      );
      final recurring = RecurringRepository(ledger);
      final date = dayOnly(DateTime.now());
      await recurring.save(
        ScheduledRule(
          'rule',
          'Membership',
          account,
          EntryKind.expense,
          500,
          Schedule(date, Cadence.monthly),
          category: 'Subscriptions',
          subscription: true,
        ),
      );
      expect((await ledger.watch().first).entries, isEmpty);
      final results = await Future.wait([
        recurring.post('rule', date),
        recurring.post('rule', date),
      ]);
      expect(results.where((result) => result).length, 1);
      final snapshot = await ledger.watch().first;
      expect(snapshot.entries.single.title, 'Membership');
      expect(snapshot.summary(date).expenses, 500);
      await ledger.deleteEntry(snapshot.entries.single);
      expect(await recurring.post('rule', date), isFalse);
    },
  );
}
