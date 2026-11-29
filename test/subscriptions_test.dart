import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/planning.dart';
import 'package:glassledger/core/recurring_repository.dart';
import 'package:glassledger/core/repository.dart';
import 'package:glassledger/features/recurring/recurring.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('deleting a subscription preserves its recorded payment', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
    addTearDown(ledger.db.close);
    final recurring = RecurringRepository(ledger);
    final today = dayOnly(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final payment = await tester.runAsync(() async {
      final account = await ledger.addAccount(
        'Checking',
        'MAD',
        AccountKind.checking,
        10000,
      );
      await recurring.save(
        ScheduledRule(
          'music',
          'Music plan',
          account,
          EntryKind.expense,
          1000,
          Schedule(yesterday, Cadence.daily),
          subscription: true,
        ),
      );
      await recurring.post('music', yesterday);
      return (await ledger.read()).entries.single;
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWith((ref) async => ledger)],
        child: const MaterialApp(home: Scaffold(body: SubscriptionsPage())),
      ),
    );
    await tester.pumpAndSettle();
    final delete = find.byTooltip('Delete Music plan');
    expect(find.text('Record due'), findsOneWidget);
    expect(tester.getSize(find.text('Music plan')).width, greaterThan(80));
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Delete Music plan?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Music plan'), findsOneWidget);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete subscription'));
    await tester.pumpAndSettle();
    expect(find.text('Music plan'), findsNothing);
    expect(find.text('Track your subscriptions'), findsOneWidget);

    await tester.runAsync(() async {
      final state = await recurring.watch().first;
      expect(state.rules, isEmpty);
      expect(state.posted, isEmpty);
      final entries = (await ledger.read()).entries;
      expect(entries.single.id, payment!.id);
      expect(entries.single.minor, 1000);
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
