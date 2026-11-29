import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'database.dart';
import 'encrypted_storage.dart';

const ledgerStorageNamespace = 'glassledger';
String get ledgerStorageDirectory =>
    Platform.isWindows ? 'finora' : ledgerStorageNamespace;

Future<LedgerDatabase> openSecureLedger({
  String namespace = ledgerStorageNamespace,
}) async {
  if (!RegExp(r'^[a-z0-9-]{1,100}$').hasMatch(namespace)) {
    throw ArgumentError.value(
      namespace,
      'namespace',
      'Invalid ledger namespace.',
    );
  }
  final support = await getApplicationSupportDirectory();
  final directory = Directory(
    path.join(
      support.path,
      namespace == ledgerStorageNamespace ? ledgerStorageDirectory : namespace,
    ),
  );
  await directory.create(recursive: true);
  final file = File(path.join(directory.path, 'ledger.sqlite'));
  final lock = await File(path.join(directory.path, 'initialization.lock'))
      .open(mode: FileMode.append);
  try {
    await lock.lock(FileLock.blockingExclusive);
    const storage = FlutterSecureStorage();
    final keyName = '$namespace.database.key.v1';
    final storedKey = await storage.read(key: keyName);
    final String key;
    if (storedKey != null) {
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(storedKey)) {
        throw StateError('The key for your Finora data could not be read.');
      }
      key = storedKey;
    } else {
      if (await file.exists() && await file.length() > 0) {
        throw StateError('The key for your Finora data is missing.');
      }
      final random = Random.secure();
      key = List.generate(
        32,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await storage.write(key: keyName, value: key);
    }

    return await openEncryptedLedger(file, key);
  } finally {
    await lock.close();
  }
}
