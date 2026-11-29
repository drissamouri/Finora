import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/repository.dart';

void main() {
  test('reset clears the ledger and allows first-run setup again', () async {
    final repository = LedgerRepository(
      LedgerDatabase(NativeDatabase.memory()),
    );
    addTearDown(repository.db.close);
    await repository.initialize('MAD', 'light', account: 'Old account');
    final account = (await repository.read()).accounts.single;
    final date = DateTime(2026, 11, 15);
    await repository.saveEntry(
      Entry(
        id: 'old-entry',
        accountId: account.id,
        kind: EntryKind.expense,
        minor: 1000,
        date: date,
        title: 'Groceries',
        category: 'Groceries',
      ),
    );
    await repository.saveBudget('MAD', 'Groceries', date, 5000);
    await repository.addGoal('Old goal', 'MAD', 10000, null);
    await repository.resetLedger();
    final fresh = await repository.read();
    expect(fresh.initialized, isFalse);
    expect(fresh.accounts, isEmpty);
    expect(fresh.entries, isEmpty);
    expect(fresh.goals, isEmpty);
    expect(fresh.budgets, isEmpty);
    expect(fresh.preferences, isEmpty);
    expect(
      await repository.db.select(repository.db.auditEntries).get(),
      isEmpty,
    );
    await repository.initialize('EUR', 'dark', account: 'New account');
    final initialized = await repository.read();
    expect(initialized.currency, 'EUR');
    expect(initialized.accounts.single.name, 'New account');
    expect(initialized.initialized, isTrue);
  });

  test(
    'posted balances and goal allocations survive a database reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'glassledger-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/ledger.sqlite');
      final first = LedgerRepository(LedgerDatabase(NativeDatabase(file)));
      final account = await first.addAccount(
        'Checking',
        'MAD',
        AccountKind.checking,
        500000,
      );
      final savings = await first.addAccount(
        'Savings',
        'MAD',
        AccountKind.savings,
        0,
      );
      final day = DateTime(2026, 11, 15);
      await first.saveEntry(
        Entry(
          id: 'income',
          accountId: account,
          kind: EntryKind.income,
          minor: 300000,
          date: day,
          title: 'Salary',
        ),
      );
      await first.saveEntry(
        Entry(
          id: 'spend',
          accountId: account,
          kind: EntryKind.expense,
          minor: 8000,
          date: day,
          title: 'Market',
          category: 'Groceries',
        ),
      );
      await first.saveEntry(
        Entry(
          id: 'move',
          accountId: account,
          destinationId: savings,
          kind: EntryKind.transfer,
          minor: 50000,
          date: day,
          title: 'Transfer',
        ),
      );
      await first.saveBudget('MAD', 'Groceries', day, 30000);
      final goal = await first.addGoal('Emergency fund', 'MAD', 100000, null);
      await first.contribute(goal, 50000, day);
      await first.db.close();

      final restored = LedgerRepository(LedgerDatabase(NativeDatabase(file)));
      addTearDown(restored.db.close);
      final snapshot = await restored.watch().first;
      final summary = LedgerSummary.calculate(
        snapshot.accounts,
        snapshot.entries,
        currency: 'MAD',
        month: day,
      );
      expect(summary.cash, 792000);
      expect(summary.byCategory['Groceries'], 8000);
      expect(snapshot.budgets.single.limit, 30000);
      expect(snapshot.goals.single.allocated, 50000);
    },
  );

  test('a cross-currency transfer rolls back as a single operation', () async {
    final repository = LedgerRepository(
      LedgerDatabase(NativeDatabase.memory()),
    );
    addTearDown(repository.db.close);
    final from = await repository.addAccount(
      'MAD wallet',
      'MAD',
      AccountKind.cash,
      9000,
    );
    final to = await repository.addAccount(
      'EUR wallet',
      'EUR',
      AccountKind.cash,
      0,
    );
    await expectLater(
      repository.saveEntry(
        Entry(
          id: 'invalid',
          accountId: from,
          destinationId: to,
          kind: EntryKind.transfer,
          minor: 8000,
          date: DateTime(2026, 11, 15),
          title: 'Invalid transfer',
        ),
      ),
      throwsArgumentError,
    );
    expect((await repository.watch().first).entries, isEmpty);
  });
}
