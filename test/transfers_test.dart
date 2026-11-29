import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/recurring_repository.dart';
import 'package:glassledger/core/repository.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_lock_fakes.dart';

void main() {
  for (final monthly in [true, false]) {
    testWidgets(
      monthly
          ? 'desktop Transfers creates and lists a monthly transfer'
          : 'mobile Transfers creates a one-time transfer',
      (tester) async {
        tester.view.physicalSize = monthly
            ? const Size(1440, 960)
            : const Size(360, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final ledger = LedgerRepository(
          LedgerDatabase(NativeDatabase.memory()),
        );
        addTearDown(ledger.db.close);
        await tester.runAsync(() async {
          await ledger.initialize(
            'MAD',
            'dark',
            account: 'Checking',
            opening: 50000,
          );
          final checking = (await ledger.read()).accounts.single.id;
          final savings = await ledger.addAccount(
            'Savings',
            'MAD',
            AccountKind.savings,
            0,
          );
          final now = DateTime.now();
          await ledger.saveEntry(
            Entry(
              id: 'last-month',
              accountId: checking,
              destinationId: savings,
              kind: EntryKind.transfer,
              minor: 8000,
              date: DateTime(now.year, now.month - 1, 2),
              title: 'Previous month transfer',
            ),
          );
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
              repositoryProvider.overrideWith((ref) async => ledger),
            ],
            child: const GlassLedgerApp(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Transfers'));
        await tester.pumpAndSettle();
        expect(find.text('Monthly schedules'), findsOneWidget);
        expect(find.text('Previous month transfer'), findsNothing);
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(find.text('Previous month transfer'), findsOneWidget);
        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();
        expect(find.text('Previous month transfer'), findsNothing);

        await tester.tap(
          monthly ? find.text('Add transfer') : find.byTooltip('Add transfer'),
        );
        await tester.pumpAndSettle();
        final kind = tester.widget<DropdownButtonFormField<EntryKind>>(
          find.byType(DropdownButtonFormField<EntryKind>),
        );
        expect(kind.initialValue, EntryKind.transfer);
        await tester.tap(find.text('Destination account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Savings · MAD').hitTestable().last);
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Amount'), '32');
        await tester.enterText(
          find.widgetWithText(TextField, 'Description or merchant (optional)'),
          'Rainy day transfer',
        );
        if (!monthly) {
          final repeat = find.text('Repeat monthly');
          await tester.ensureVisible(repeat);
          await tester.tap(repeat);
          await tester.pumpAndSettle();
        }
        final save = find.text('Save transaction');
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();

        expect(
          find.text('Rainy day transfer'),
          monthly ? findsNWidgets(2) : findsOneWidget,
        );
        await tester.runAsync(() async {
          final rules = (await RecurringRepository(ledger).watch().first).rules;
          expect(rules, hasLength(monthly ? 1 : 0));
          if (monthly) expect(rules.single.kind, EntryKind.transfer);
          final entries = (await ledger.read()).entries;
          expect(entries.first.title, 'Rainy day transfer');
          expect(entries.first.minor, 3200);
          expect(entries.first.kind, EntryKind.transfer);
        });
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}
