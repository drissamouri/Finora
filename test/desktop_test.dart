import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/planning.dart';
import 'package:glassledger/core/recurring_repository.dart';
import 'package:glassledger/core/repository.dart';
import 'package:glassledger/features/dashboard/dashboard.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_lock_fakes.dart';

void main() {
  testWidgets(
    'the Cash flow horizon shows future savings without current-month history',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = LedgerRepository(
        LedgerDatabase(NativeDatabase.memory()),
      );
      addTearDown(repository.db.close);
      await tester.runAsync(() async {
        await repository.initialize(
          'MAD',
          'dark',
          account: 'Checking',
          opening: 0,
        );
        final cash = (await repository.read()).accounts.single;
        final today = DateTime.now();
        await repository.saveEntry(
          Entry(
            id: 'actual',
            accountId: cash.id,
            kind: EntryKind.income,
            minor: 999000,
            date: today,
            title: 'Past income',
          ),
        );
        await RecurringRepository(repository).save(
          ScheduledRule(
            'salary',
            'Salary',
            cash.id,
            EntryKind.income,
            10000,
            Schedule(DateTime(today.year, today.month + 2, 0), Cadence.monthly),
          ),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
            repositoryProvider.overrideWith((ref) async => repository),
          ],
          child: const GlassLedgerApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      final cashFlow = find.byType(CashFlowCard);
      final selector = find.descendant(
        of: cashFlow,
        matching: find.text('Past 30 days'),
      );
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next 3 months').hitTestable().last);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: cashFlow, matching: find.text('300.00 MAD')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cashFlow, matching: find.text('9,990.00 MAD')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: cashFlow,
          matching: find.text('300.00 MAD unspent after goal funding'),
        ),
        findsOneWidget,
      );
      final chart = tester.widget<LineChart>(
        find.descendant(of: cashFlow, matching: find.byType(LineChart)),
      );
      expect(chart.data.lineBarsData.single.spots.map((point) => point.y), [
        100,
        200,
        300,
      ]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('desktop expense entry validates and refreshes the dashboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = LedgerRepository(
      LedgerDatabase(NativeDatabase.memory()),
    );
    addTearDown(repository.db.close);
    await tester.runAsync(
      () => repository.initialize(
        'MAD',
        'dark',
        account: 'Checking',
        opening: 500000,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
          repositoryProvider.overrideWith((ref) async => repository),
        ],
        child: const GlassLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Accounts'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('Add transaction'));
    await tester.pumpAndSettle();
    final save = find.text('Save transaction');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid amount.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '80');
    await tester.enterText(
      find.widgetWithText(TextField, 'Description or merchant (optional)'),
      'Market',
    );
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('4,920.00 MAD'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
