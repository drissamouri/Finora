import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finora/app/state.dart';
import 'package:finora/core/database.dart';
import 'package:finora/core/finora_data.dart';
import 'package:finora/core/recurring_repository.dart';
import 'package:finora/core/repository.dart';
import 'package:finora/features/accounts/accounts.dart';
import 'package:finora/features/dashboard/dashboard.dart';
import 'package:finora/features/goals/goals.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late LedgerRepository ledger;
  late RecurringRepository recurring;
  late String checkingId;
  late DateTime today;

  setUp(() async {
    ledger = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
    recurring = RecurringRepository(ledger);
    checkingId = await ledger.addAccount(
      'Checking',
      'MAD',
      AccountKind.checking,
      100000,
    );
    today = dayOnly(DateTime.now());
    await recurring.saveFundedGoal(
      name: 'Road trip',
      sourceId: checkingId,
      target: 20000,
      monthly: 5000,
      start: today,
      due: DateTime(today.year, today.month + 6, 1),
    );
  });

  tearDown(() => ledger.db.close());

  test(
    'funding a goal reduces the account total without counting as spending',
    () async {
      await ledger.addAccount('Bank savings', 'MAD', AccountKind.savings, 1000);
      final snapshot = await ledger.read();
      final report = snapshot.currencyReport(today);
      expect(report.balances!.netWorth, 96000);
      expect(report.activity!.expenses, 0);
      expect(snapshot.goals.single.allocated, 5000);
      expect(
        snapshot.standaloneAccounts.map((account) => account.name),
        unorderedEquals(['Checking', 'Bank savings']),
      );
      await recurring.withdrawFromGoal(
        snapshot.goals.single.id,
        checkingId,
        2000,
      );
      final updated = await ledger.read();
      expect(updated.currencyReport(today).balances!.netWorth, 98000);
      expect(updated.goals.single.allocated, 3000);
    },
  );

  Future<void> recordOlderIncome(DateTime start) => ledger.saveEntry(
    Entry(
      id: 'older-pay',
      accountId: checkingId,
      kind: EntryKind.income,
      minor: 10000,
      date: DateTime(start.year, start.month, start.day - 1),
      title: 'Pay',
    ),
  );

  test(
    'an earlier first contribution records due transfers up to the target',
    () async {
      final start = DateTime(today.year, today.month - 2, 1);
      await recordOlderIncome(start);
      final goalId = await recurring.saveFundedGoal(
        name: 'Laptop',
        sourceId: checkingId,
        target: 11000,
        monthly: 5000,
        start: start,
      );
      await recurring.postDue(today);

      final snapshot = await ledger.read();
      final goal = snapshot.goals.singleWhere((item) => item.id == goalId);
      final transfers =
          snapshot.entries
              .where((entry) => entry.destinationId == goal.savingsAccountId)
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
      expect(transfers.map((entry) => entry.date), [
        start,
        DateTime(today.year, today.month - 1, 1),
        DateTime(today.year, today.month, 1),
      ]);
      expect(transfers.map((entry) => entry.minor), [5000, 5000, 1000]);
      expect(goal.allocated, 11000);
    },
  );

  test('editing the first contribution fills earlier months once', () async {
    final earlierDay = today.day == 1 ? 2 : 1;
    final start = DateTime(today.year, today.month - 2, earlierDay);
    await recordOlderIncome(start);
    final before = await ledger.read();
    final goal = before.goals.single;
    final recorded = before.entries.singleWhere((entry) => entry.goalFunding);
    await recurring.updateFundedGoal(
      id: goal.id,
      name: goal.name,
      target: goal.target,
      monthly: 5000,
      sourceId: checkingId,
      firstContribution: start,
      due: goal.due,
    );
    await recurring.postDue(today);

    final after = await ledger.read();
    final transfers = after.entries
        .where((entry) => entry.goalFunding)
        .toList();
    expect(
      transfers.map((entry) => entry.date),
      unorderedEquals([
        start,
        DateTime(today.year, today.month - 1, earlierDay),
        today,
      ]),
    );
    expect(
      transfers.singleWhere((entry) => entry.date == today).id,
      recorded.id,
    );
    expect(after.goals.single.allocated, 15000);
    final state = await recurring.watch().first;
    final rule = state.rules.single;
    expect(rule.schedule.start, start);
    expect(
      state.isPosted(rule, DateTime(today.year, today.month, earlierDay)),
      isTrue,
    );
  });

  Future<void> withPage(
    WidgetTester tester,
    Widget page,
    Future<void> Function() verify,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWith((ref) async => ledger)],
        child: MaterialApp(home: Scaffold(body: page)),
      ),
    );
    await tester.pumpAndSettle();
    try {
      await verify();
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  }

  testWidgets('Accounts shows ordinary savings and hides goal savings', (
    tester,
  ) async {
    await tester.runAsync(
      () => ledger.addAccount('Bank savings', 'MAD', AccountKind.savings, 1000),
    );
    await withPage(tester, const AccountsPage(), () async {
      expect(find.text('Bank savings'), findsOneWidget);
      expect(find.text('Road trip'), findsNothing);
    });
  });

  testWidgets(
    'month-end card includes each active account and excludes goal reserves',
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final names = ['Travel cash', 'Household', 'Bank savings', 'Emergency'];
      await tester.runAsync(() async {
        for (final name in names) {
          await ledger.addAccount(name, 'MAD', AccountKind.savings, 1000);
        }
      });
      await withPage(tester, const DashboardPage(), () async {
        expect(find.text('Left this month'), findsOneWidget);
        for (final name in ['Checking', ...names]) {
          expect(find.text(name), findsOneWidget);
        }
        expect(find.text('Road trip'), findsNothing);
        expect(find.text('990.00 MAD'), findsOneWidget);
      });
    },
  );

  testWidgets('Goals shows the posted savings and estimated completion', (
    tester,
  ) async {
    await withPage(tester, const GoalsPage(), () async {
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('50.00 MAD of 200.00 MAD saved'), findsOneWidget);
      final monthEnd = DateTime(today.year, today.month + 4, 0);
      final completion = DateTime(
        monthEnd.year,
        monthEnd.month,
        today.day.clamp(1, monthEnd.day),
      );
      expect(
        find.textContaining(
          'Estimated completion · ${DateFormat.yMMMd().format(completion)}',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('editing a funded goal preserves the saved transfers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await withPage(tester, const GoalsPage(), () async {
      await tester.tap(find.byTooltip('Open Road trip'));
      await tester.pumpAndSettle();
      final edit = find.text('Edit goal');
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Goal name'),
        'Trip',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Target amount'),
        '250',
      );
      final monthly = find.widgetWithText(TextField, 'Monthly contribution');
      await tester.ensureVisible(monthly);
      await tester.enterText(monthly, '75');

      final earlier = DateTime(today.year, today.month - 1, 1);
      final firstDate = find.textContaining('First contribution ·');
      expect(
        find.text('First contribution · ${DateFormat.yMMMd().format(today)}'),
        findsOneWidget,
      );
      await tester.ensureVisible(firstDate);
      await tester.tap(firstDate);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter Date'),
        DateFormat('MM/dd/yyyy').format(earlier),
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'eligible months without a recorded monthly contribution',
        ),
        findsOneWidget,
      );

      final clear = find.byTooltip('Clear date');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      final save = find.text('Save goal');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        final snapshot = await ledger.read();
        final funding = (await recurring.watch().first).rules.single;
        expect(snapshot.goals.single.name, 'Trip');
        expect(snapshot.goals.single.target, 25000);
        expect(snapshot.goals.single.allocated, 5000);
        expect(snapshot.goals.single.due, isNull);
        expect(snapshot.entries.single.minor, 5000);
        expect(funding.minor, 7500);
        expect(funding.accountId, checkingId);
        expect(funding.schedule.start, earlier);
      });
      expect(find.text('Withdraw from goal'), findsOneWidget);
    });
  });
}
