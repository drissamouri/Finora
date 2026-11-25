import 'dart:io';

import 'package:drift/drift.dart' show MigrationStrategy, Table, TableInfo;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/repository.dart';

class _VersionOneDatabase extends LedgerDatabase {
  _VersionOneDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      for (final table in <TableInfo<Table, dynamic>>[
        accounts,
        categories,
        entries,
        entrySplits,
        budgets,
        goals,
        goalContributions,
        preferences,
        auditEntries,
      ]) {
        await migrator.createTable(table);
      }
      await customStatement(
        'ALTER TABLE entries DROP COLUMN destination_minor',
      );
    },
  );
}

void main() {
  test(
    'a version-one ledger keeps accounts while installing the new tables',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'glassledger-migration-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/ledger.sqlite');
      final old = _VersionOneDatabase(NativeDatabase(file));
      final legacy = LedgerRepository(old);
      await legacy.initialize('MAD', 'dark');
      final checking = await legacy.addAccount(
        'Checking',
        'MAD',
        AccountKind.checking,
        123450,
      );
      final savings = await legacy.addAccount(
        'Savings',
        'MAD',
        AccountKind.savings,
        0,
      );
      await old.customStatement(
        'INSERT INTO entries (id, account_id, destination_id, kind, '
        'title, posted_on, minor, created_at, modified_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'legacy-transfer',
          checking,
          savings,
          'transfer',
          'Deposit',
          '2025-05-01',
          450,
          1746057600,
          1746057600,
        ],
      );
      await old.close();

      final db = LedgerDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final snapshot = await LedgerRepository(db).watch().first;
      expect(
        snapshot.accounts.firstWhere((row) => row.id == checking).opening,
        123450,
      );
      expect(snapshot.entries.single.destinationMinor, isNull);
      final balances = snapshot.summary(DateTime.now()).balances;
      expect(balances[checking], 123000);
      expect(balances[savings], 450);
      expect(await db.select(db.recurringRules).get(), isEmpty);
      expect(await db.select(db.holdings).get(), isEmpty);
      expect(await db.select(db.exchangeRatesTable).get(), isEmpty);
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
          'user_version',
        ),
        4,
      );
    },
  );
}
