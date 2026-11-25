import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/planning.dart';
import 'package:glassledger/core/recurring_repository.dart';
import 'package:glassledger/core/repository.dart';

void main() {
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
