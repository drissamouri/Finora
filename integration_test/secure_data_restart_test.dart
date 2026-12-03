import 'dart:io';

import 'package:finora/core/platform_storage.dart';
import 'package:finora/core/recurring_repository.dart';
import 'package:finora/features/settings/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finora/app/app.dart';
import 'package:finora/app/glass.dart';
import 'package:finora/app/state.dart';
import 'package:finora/core/secure_database.dart';
import 'package:finora/core/finora_data.dart';
import 'package:finora/core/repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../test/support/app_lock_fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('opening a fresh app session preserves the ledger dashboard', (
    tester,
  ) async {
    final namespace = 'finora-integration-${newId.v4()}';
    final support = await getApplicationSupportDirectory();
    final directory = Directory(path.join(support.path, namespace));
    addTearDown(() async {
      await finoraStorage.delete(key: '$namespace.database.key.v1');
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final first = LedgerRepository(
      await openSecureFinora(namespace: namespace),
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
    await RecurringRepository(first).saveFundedGoal(
      name: 'Emergency fund',
      sourceId: cash,
      target: 100000,
      monthly: 5000,
      start: date,
    );
    for (final name in ['Cash wallet', 'Travel savings', 'Household']) {
      await first.addAccount(name, 'MAD', AccountKind.savings, 0);
    }
    await first.db.close();

    final file = File(path.join(directory.path, 'finora.sqlite'));
    final header = await file.openRead(0, 16).expand((chunk) => chunk).toList();
    expect(header.length, 16);
    expect(String.fromCharCodes(header), isNot(startsWith('SQLite format 3')));
    final second = LedgerRepository(
      await openSecureFinora(namespace: namespace),
    );
    addTearDown(second.db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
          repositoryProvider.overrideWith((ref) async => second),
        ],
        child: const FinoraApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('7,870.00 MAD'), findsWidgets);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Cash wallet'), findsOneWidget);
    expect(find.text('Travel savings'), findsOneWidget);
    expect(find.text('Household'), findsOneWidget);
    final outlook = find
        .ancestor(
          of: find.text('Left this month'),
          matching: find.byType(GlassPanel),
        )
        .first;
    expect(
      find.descendant(of: outlook, matching: find.text('Emergency fund')),
      findsNothing,
    );
    final moreButton = find.byTooltip('More');
    final more = moreButton.evaluate().isNotEmpty
        ? moreButton
        : find.text('More');
    if (more.evaluate().isNotEmpty) {
      await tester.tap(more);
      await tester.pumpAndSettle();
    }
    final settings = find.text('Settings');
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final about = find.text('Made by Driss Amouri');
    if (about.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        about,
        275,
        scrollable: find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    expect(about, findsOneWidget);
    expect(find.text('github.com/drissamouri'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
