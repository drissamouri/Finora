import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'database.dart';
import 'encrypted_storage.dart';
import 'platform_storage.dart';

const finoraStorageNamespace = 'finora';
const _legacyNamespace = 'glassledger';
bool get usesLegacyStorageIdentity => Platform.isWindows || Platform.isAndroid;
String get finoraStorageDirectory =>
    Platform.isAndroid ? _legacyNamespace : finoraStorageNamespace;

Future<LedgerDatabase> openSecureFinora({
  String namespace = finoraStorageNamespace,
}) async {
  if (!RegExp(r'^[a-z0-9-]{1,100}$').hasMatch(namespace)) {
    throw ArgumentError.value(
      namespace,
      'namespace',
      'Invalid storage namespace.',
    );
  }
  final support = await getApplicationSupportDirectory();
  final directory = Directory(
    path.join(
      support.path,
      namespace == finoraStorageNamespace ? finoraStorageDirectory : namespace,
    ),
  );
  await directory.create(recursive: true);
  final lock = await File(path.join(directory.path, 'initialization.lock'))
      .open(mode: FileMode.append);
  try {
    await lock.lock(FileLock.blockingExclusive);
    // Existing databases keep their filename and the key they were saved with.
    final legacyFile = File(path.join(directory.path, 'ledger.sqlite'));
    final file = await legacyFile.exists()
        ? legacyFile
        : File(path.join(directory.path, 'finora.sqlite'));
    final keyNamespace =
        namespace == finoraStorageNamespace && usesLegacyStorageIdentity
        ? _legacyNamespace
        : namespace;
    final keyName = '$keyNamespace.database.key.v1';
    final storedKey = await finoraStorage.read(key: keyName);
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
      await finoraStorage.write(key: keyName, value: key);
    }

    return await openEncryptedLedger(file, key);
  } finally {
    await lock.close();
  }
}
