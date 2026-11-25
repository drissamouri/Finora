import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/app_lock.dart';

import 'support/app_lock_fakes.dart';

void main() {
  test('PIN enrollment uses salted verifiers and locks on restart', () async {
    final storage = MemoryAppLockStorage();
    final first = AppLockController(storage);
    addTearDown(first.dispose);
    await first.initialize();
    expect(first.phase, AppLockPhase.disabled);
    await first.enable('122436');
    final firstRecord = jsonDecode(storage.value!) as Map<String, dynamic>;
    expect(storage.value, isNot(contains('122436')));
    await first.changePin('122436', '122436');
    final secondRecord = jsonDecode(storage.value!) as Map<String, dynamic>;
    expect(firstRecord['salt'], isNot(secondRecord['salt']));
    expect(firstRecord['verifier'], isNot(secondRecord['verifier']));

    final restarted = AppLockController(storage);
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.phase, AppLockPhase.locked);
    await restarted.unlock('122436');
    expect(restarted.phase, AppLockPhase.unlocked);
  });

  test(
    'failed attempts throttle across restarts and reset on success',
    () async {
      final storage = MemoryAppLockStorage();
      var now = DateTime.utc(2026, 11, 25);
      AppLockController newSession() {
        final controller = AppLockController(
          storage,
          derivePin: testPinDeriver,
          now: () => now,
        );
        addTearDown(controller.dispose);
        return controller;
      }

      final controller = newSession();
      await controller.initialize();
      await controller.enable('122436');
      controller.lock();
      for (var attempt = 0; attempt < 5; attempt++) {
        await expectLater(
          controller.unlock('975310'),
          throwsA(isA<AppLockException>()),
        );
      }

      final restarted = newSession();
      await restarted.initialize();
      expect(restarted.retryAfter, const Duration(seconds: 30));
      await expectLater(
        restarted.unlock('122436'),
        throwsA(isA<AppLockException>()),
      );
      now = now.add(const Duration(seconds: 31));
      await restarted.unlock('122436');
      restarted.lock();
      await expectLater(
        restarted.unlock('975310'),
        throwsA(isA<AppLockException>()),
      );
      expect(restarted.retryAfter, Duration.zero);
    },
  );

  test('PIN changes and removal require the current PIN', () async {
    final storage = MemoryAppLockStorage();
    final controller = AppLockController(storage, derivePin: testPinDeriver);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.enable('122436');
    await expectLater(
      controller.changePin('975310', '123456'),
      throwsA(isA<AppLockException>()),
    );
    await expectLater(
      controller.disable('975310'),
      throwsA(isA<AppLockException>()),
    );
    await controller.changePin('122436', '123456');
    controller.lock();
    await expectLater(
      controller.unlock('122436'),
      throwsA(isA<AppLockException>()),
    );
    await controller.unlock('123456');
    await controller.disable('123456');

    final restarted = AppLockController(storage, derivePin: testPinDeriver);
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.phase, AppLockPhase.disabled);
  });

  test(
    'unreadable configuration and failed attempt writes fail closed',
    () async {
      final storage = MemoryAppLockStorage()..value = '{"version":1}';
      final controller = AppLockController(storage, derivePin: testPinDeriver);
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(controller.phase, AppLockPhase.unavailable);
      storage.value = null;
      storage.readFails = true;
      await controller.initialize();
      expect(controller.phase, AppLockPhase.unavailable);
      storage.readFails = false;
      await controller.initialize();
      await controller.enable('122436');
      controller.lock();
      storage.writeFails = true;
      await expectLater(
        controller.unlock('975310'),
        throwsA(isA<AppLockException>()),
      );
      expect(controller.phase, AppLockPhase.unavailable);
    },
  );

  test('an interrupted unlock cannot reveal the ledger on return', () async {
    final storage = MemoryAppLockStorage();
    Completer<void>? holdDerivation;
    final controller = AppLockController(
      storage,
      derivePin: (pin, salt) async {
        await holdDerivation?.future;
        return testPinDeriver(pin, salt);
      },
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.enable('122436');
    controller.lock();
    holdDerivation = Completer<void>();
    final unlocking = controller.unlock('122436');
    controller.setForeground(false);
    controller.setForeground(true);
    holdDerivation.complete();
    await expectLater(unlocking, throwsA(isA<AppLockException>()));
    expect(controller.phase, AppLockPhase.locked);
  });

  test('retrying secure storage preserves a failed attempt', () async {
    final storage = MemoryAppLockStorage();
    final controller = AppLockController(storage, derivePin: testPinDeriver);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.enable('122436');
    controller.lock();
    for (var attempt = 0; attempt < 4; attempt++) {
      await expectLater(
        controller.unlock('975310'),
        throwsA(isA<AppLockException>()),
      );
    }

    storage.writeFails = true;
    await expectLater(
      controller.unlock('975310'),
      throwsA(isA<AppLockException>()),
    );
    expect(controller.phase, AppLockPhase.unavailable);
    await controller.initialize();
    expect(controller.phase, AppLockPhase.unavailable);

    storage.writeFails = false;
    await controller.initialize();
    expect(controller.phase, AppLockPhase.locked);
    expect(controller.retryAfter, greaterThan(Duration.zero));
    await expectLater(
      controller.unlock('122436'),
      throwsA(isA<AppLockException>()),
    );
  });
}
