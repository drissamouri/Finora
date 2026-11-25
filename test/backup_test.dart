import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/backup.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/exchange_rates.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/repository.dart';

void main() {
  test('restoring the same authenticated backup twice preserves one copy of each row', () async {
    final db = LedgerDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = LedgerRepository(db);
    await repository.initialize(
      'MAD',
      'dark',
      account: 'Checking',
      opening: 1234,
    );
    final backup = await LedgerBackup(db).create('test backup passphrase');
    await LedgerBackup(db).restore(backup, 'test backup passphrase');
    await LedgerBackup(db).restore(backup, 'test backup passphrase');
    final snapshot = await repository.watch().first;
    expect(snapshot.accounts.single.opening, 1234);
    expect(snapshot.initialized, isTrue);
  });

  test('a modified backup cannot change the destination ledger', () async {
    final db = LedgerDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = LedgerRepository(db);
    await repository.initialize(
      'MAD',
      'dark',
      account: 'Checking',
      opening: 1234,
    );
    final encrypted = await LedgerBackup(db).create('test backup passphrase');
    final damaged = Uint8List.fromList(encrypted)..[encrypted.length - 1] ^= 1;
    await expectLater(
      LedgerBackup(db).restore(damaged, 'test backup passphrase'),
      throwsFormatException,
    );
    expect((await repository.watch().first).accounts.single.opening, 1234);
  });

  test(
    'encrypted backups restore rates and both legs of an exchange',
    () async {
      final db = LedgerDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repository = LedgerRepository(db);
      final date = DateTime(2025, 5, 15);
      final dollars = await repository.addAccount(
        'US',
        'USD',
        AccountKind.cash,
        1000,
      );
      final euros = await repository.addAccount(
        'EU',
        'EUR',
        AccountKind.cash,
        0,
      );
      final rate = ExchangeRate('USD', 'EUR', date, '0.93');
      final transfer = Entry(
        id: 'fx',
        accountId: dollars,
        destinationId: euros,
        kind: EntryKind.transfer,
        minor: 100,
        destinationMinor: 91,
        date: date,
        title: 'Cash exchange',
      );
      await repository.saveExchangeRate(rate);
      await repository.saveEntry(transfer);
      const password = 'test exchange passphrase';
      final backup = LedgerBackup(db);
      final archive = await backup.create(password);
      await repository.deleteExchangeRate(rate);
      await repository.deleteEntry(transfer);
      await backup.restore(archive, password);
      final restored = await repository.watch().first;
      expect(restored.exchangeRates.single.description, '1 USD = 0.93 EUR');
      expect(restored.entries.single.destinationMinor, 91);
      expect(restored.summary(date, currency: 'EUR').balances[euros], 91);
      expect(
        restored.currencyReport(date, currency: 'EUR').balances!.netWorth,
        928,
      );
      expect(
        (await db.select(db.auditEntries).get()).single.action,
        'Exchange rate added',
      );
    },
  );
}
