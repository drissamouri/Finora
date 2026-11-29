import 'dart:io';

import 'package:drift/native.dart';

import 'database.dart';

Future<LedgerDatabase> openEncryptedLedger(File file, String key) async {
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) {
    throw StateError('The key for your Finora data could not be read.');
  }
  final db = LedgerDatabase(
    NativeDatabase.createInBackground(
      file,
      setup: (native) {
        try {
          if (native.select('PRAGMA cipher').isEmpty) {
            throw StateError('Encrypted SQLite is unavailable.');
          }
          native.execute("PRAGMA cipher = 'chacha20'");
          if (native.select('PRAGMA cipher').single.values.single !=
              'chacha20') {
            throw StateError('The requested cipher is unavailable.');
          }
          native.execute("PRAGMA key = '$key'");
          native.select('SELECT count(*) FROM sqlite_master');
        } catch (_) {
          throw StateError('Encrypted SQLite could not open this database.');
        }
      },
    ),
  );
  try {
    await db.customSelect('SELECT 1').getSingle();
    return db;
  } catch (_) {
    await db.close();
    rethrow;
  }
}
