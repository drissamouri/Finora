import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/repository.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_lock_fakes.dart';

void main() {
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
