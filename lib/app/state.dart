import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_lock.dart';
import '../core/repository.dart';
import '../core/secure_database.dart';

final appLockStorageProvider = Provider<AppLockStorage>(
  (ref) => const SecureAppLockStorage(),
);

final appLockProvider = Provider<AppLockController>((ref) {
  final controller = AppLockController(ref.watch(appLockStorageProvider));
  ref.onDispose(controller.dispose);
  return controller;
});

final repositoryProvider = FutureProvider<LedgerRepository>((ref) async {
  final db = await openSecureLedger();
  if (!ref.mounted) {
    await db.close();
    throw StateError('The application closed before the ledger opened.');
  }
  ref.onDispose(db.close);
  return LedgerRepository(db);
});

final ledgerProvider = StreamProvider<LedgerSnapshot>((ref) async* {
  final repository = await ref.watch(repositoryProvider.future);
  yield* repository.watch();
});
