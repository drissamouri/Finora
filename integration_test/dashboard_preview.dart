import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finora/app/app.dart';
import 'package:finora/app/state.dart';
import 'package:finora/core/database.dart';
import 'package:finora/core/repository.dart';

import '../test/support/app_lock_fakes.dart';
import '../test/support/dashboard_fixture.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
  await seedDashboard(repository, 'light');
  runApp(
    ProviderScope(
      overrides: [
        appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
        repositoryProvider.overrideWith((ref) async => repository),
      ],
      child: const FinoraApp(),
    ),
  );
}
