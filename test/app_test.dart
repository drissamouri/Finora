import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/repository.dart';
import 'package:glassledger/features/dashboard/dashboard.dart';

import 'support/app_lock_fakes.dart';

void main() {
  testWidgets(
    'first launch can create a checking account and reach the dashboard',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = LedgerRepository(
        LedgerDatabase(NativeDatabase.memory()),
      );
      addTearDown(repository.db.close);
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
      await tester.enterText(
        find.widgetWithText(TextField, 'First account (optional)'),
        'Checking',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Opening balance (optional)'),
        '5000',
      );
      final start = find.text('Open Finora');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(find.text('Net worth'), findsOneWidget);
      expect(find.text('Left this month'), findsOneWidget);
      expect(find.text('Spending by category'), findsOneWidget);
      expect(find.text('5,000.00 MAD'), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(DashboardPage),
          matching: find.byType(Scrollable),
        ),
        findsNothing,
      );
      expect(find.text('Goals'), findsOneWidget);
      expect(find.text('Transfers'), findsOneWidget);
      expect(find.text('Budgets'), findsNothing);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Subscriptions'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
