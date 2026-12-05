import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finora/app/app.dart';
import 'package:finora/app/state.dart';
import 'package:finora/core/database.dart';
import 'package:finora/core/repository.dart';
import 'package:finora/features/dashboard/dashboard.dart';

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
          child: const FinoraApp(),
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
      expect(find.text('Subscriptions'), findsOneWidget);
      expect(find.text('Activity'), findsNothing);
      final add = find.byTooltip('Add transaction');
      final more = find.byTooltip('More');
      expect(
        tester.getCenter(add).dx,
        greaterThan(tester.getCenter(find.text('Goals')).dx),
      );
      expect(tester.getCenter(add).dy, greaterThan(tester.getCenter(more).dy));
      expect(
        tester.getCenter(more).dx,
        greaterThan(tester.getCenter(find.text('Dashboard')).dx),
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('Transactions'), findsOneWidget);
      expect(add, findsNothing);
      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();
      expect(add, findsNothing);
      expect(find.text('Add transaction'), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      await tester.pumpAndSettle();
      expect(find.text('Keyboard shortcuts'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Keyboard shortcuts'), findsNothing);

      for (final (title, section) in [
        ('Privacy Policy', 'Information on your device'),
        ('Terms of Service', 'What Finora does'),
      ]) {
        final document = find.text(title);
        await tester.scrollUntilVisible(
          document,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(document);
        await tester.runAsync(
          () => rootBundle.loadString(
            title == 'Privacy Policy' ? 'PRIVACY.md' : 'TERMS.md',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(section), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text(section), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
