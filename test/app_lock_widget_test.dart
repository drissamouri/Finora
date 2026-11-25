import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/app_lock.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/repository.dart';
import 'package:glassledger/features/settings/app_lock_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_lock_fakes.dart';

void main() {
  testWidgets('startup, backgrounding, and inactivity gate the ledger', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final storage = MemoryAppLockStorage();
    final setup = AppLockController(storage, derivePin: testPinDeriver);
    await setup.initialize();
    await setup.enable('122436');
    await setup.setTimeout(1);
    setup.dispose();

    final repository = LedgerRepository(
      LedgerDatabase(NativeDatabase.memory()),
    );
    addTearDown(repository.db.close);
    await tester.runAsync(
      () => repository.initialize(
        'MAD',
        'dark',
        account: 'Private checking',
        opening: 500000,
      ),
    );
    var ledgerOpened = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLockProvider.overrideWith((ref) {
            final controller = AppLockController(
              storage,
              derivePin: testPinDeriver,
            );
            ref.onDispose(controller.dispose);
            return controller;
          }),
          repositoryProvider.overrideWith((ref) async {
            ledgerOpened = true;
            return repository;
          }),
        ],
        child: const GlassLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('GlassLedger is locked'), findsOneWidget);
    expect(ledgerOpened, isFalse);
    expect(find.text('Net worth'), findsNothing);

    Future<void> submitPin(String pin) async {
      await tester.enterText(find.widgetWithText(TextField, 'App PIN'), pin);
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
    }

    await submitPin('975310');
    expect(find.text('The PIN is incorrect.'), findsOneWidget);
    expect(ledgerOpened, isFalse);
    await submitPin('122436');
    expect(ledgerOpened, isTrue);
    expect(find.text('Net worth'), findsOneWidget);

    await tester.tap(find.text('Add transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Save transaction'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.text('GlassLedger is locked'), findsOneWidget);
    expect(find.text('Save transaction'), findsNothing);
    expect(find.text('Net worth'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await submitPin('122436');
    expect(find.text('Save transaction'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 45));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(400, 70));
    await mouse.moveTo(const Offset(450, 70));
    await mouse.removePointer();
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Net worth'), findsOneWidget);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text('GlassLedger is locked'), findsOneWidget);
    expect(find.text('Net worth'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('PIN setup requires confirmation and removal verifies the PIN', (
    tester,
  ) async {
    final controller = AppLockController(
      MemoryAppLockStorage(),
      derivePin: testPinDeriver,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appLockProvider.overrideWithValue(controller)],
        child: const MaterialApp(home: Scaffold(body: AppLockSettings())),
      ),
    );

    Future<void> press(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> enter(String label, String pin) =>
        tester.enterText(find.widgetWithText(TextField, label), pin);

    await press('Set up PIN');
    await enter('New PIN', '122436');
    await enter('Confirm new PIN', '975310');
    await press('Enable app lock');
    expect(find.text('The new PINs do not match.'), findsOneWidget);
    expect(controller.phase, AppLockPhase.disabled);

    await enter('Confirm new PIN', '122436');
    await press('Enable app lock');
    expect(find.text('Lock now'), findsOneWidget);
    await press('Turn off app lock');
    await enter('Current PIN', '975310');
    await press('Turn off');
    expect(find.text('The PIN is incorrect.'), findsOneWidget);
    expect(controller.phase, AppLockPhase.unlocked);

    await enter('Current PIN', '122436');
    await press('Turn off');
    expect(find.text('Set up PIN'), findsOneWidget);
    expect(controller.phase, AppLockPhase.disabled);
  });
}
