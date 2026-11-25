import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/secure_database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../test/support/app_lock_fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('opening a fresh app session preserves the ledger dashboard', (
    tester,
  ) async {
    final namespace = 'glassledger-integration-${newId.v4()}';
    final support = await getApplicationSupportDirectory();
    final directory = Directory(path.join(support.path, namespace));
    addTearDown(() async {
      await const FlutterSecureStorage().delete(
        key: '$namespace.database.key.v1',
      );
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final first = LedgerRepository(
      await openSecureLedger(namespace: namespace),
    );
    await first.initialize('MAD', 'dark', account: 'Checking', opening: 500000);
    final cash = (await first.watch().first).accounts.single.id;
    final savings = await first.addAccount(
      'Savings',
      'MAD',
      AccountKind.savings,
      0,
    );
    final date = DateTime.now();
    for (final entry in [
      Entry(
        id: 'salary',
        accountId: cash,
        kind: EntryKind.income,
        minor: 300000,
        date: date,
        title: 'Salary',
      ),
      Entry(
        id: 'groceries',
        accountId: cash,
        kind: EntryKind.expense,
        minor: 8000,
        date: date,
        title: 'Groceries',
        category: 'Groceries',
      ),
      Entry(
        id: 'transfer',
        accountId: cash,
        destinationId: savings,
        kind: EntryKind.transfer,
        minor: 50000,
        date: date,
        title: 'Transfer',
      ),
    ]) {
      await first.saveEntry(entry);
    }
    await first.saveBudget('MAD', 'Groceries', date, 30000);
    await first.addGoal('Emergency fund', 'MAD', 100000, null);
    await first.db.close();

    final file = File(path.join(directory.path, 'ledger.sqlite'));
    final header = await file.openRead(0, 16).expand((chunk) => chunk).toList();
    expect(header.length, 16);
    expect(String.fromCharCodes(header), isNot(startsWith('SQLite format 3')));
    final second = LedgerRepository(
      await openSecureLedger(namespace: namespace),
    );
    addTearDown(second.db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
          repositoryProvider.overrideWith((ref) async => second),
        ],
        child: const GlassLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('7,920.00 MAD'), findsWidgets);
    expect(find.text('Dashboard'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
