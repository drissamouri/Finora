import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/recurring_repository.dart';
import 'package:glassledger/core/repository.dart';
import 'package:glassledger/features/accounts/accounts.dart';
import 'package:glassledger/features/goals/goals.dart';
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
      });
      expect(find.text('Manage savings account'), findsOneWidget);
    });
  });
}
