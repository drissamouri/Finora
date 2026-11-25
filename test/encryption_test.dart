import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/encrypted_storage.dart';
import 'package:glassledger/core/repository.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test(
    'production cipher reopens with its key and rejects unkeyed access',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'glassledger-cipher-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/ledger.sqlite');
      final key = 'ab' * 32;
      final first = await openEncryptedLedger(file, key);
      await LedgerRepository(
        first,
      ).initialize('MAD', 'dark', account: 'Private checking', opening: 123450);
      await first.close();

      final header = ascii.decode(
        (await file.readAsBytes()).take(16).toList(),
        allowInvalid: true,
      );
      expect(header, isNot(startsWith('SQLite format 3')));
      final unkeyed = sqlite3.open(file.path);
      try {
        expect(
          () => unkeyed.select('SELECT * FROM accounts'),
          throwsA(isA<SqliteException>()),
        );
      } finally {
        unkeyed.close();
      }
      final reopened = await openEncryptedLedger(file, key);
      addTearDown(reopened.close);
      final snapshot = await LedgerRepository(reopened).watch().first;
      expect(snapshot.accounts.single.opening, 123450);
    },
  );
}
