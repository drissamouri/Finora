import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/core/csv_import.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/repository.dart';

void main() {
  test('CSV preview handles quoted descriptions, duplicate rows, and invalid dates', () {
    const account = LedgerAccount(
      'a',
      'Checking',
      'MAD',
      AccountKind.checking,
      0,
    );
    final file = CsvLedgerFile.parse(
      'Date,Amount,Description,Category\n'
      '2026-01-01,-80,"Market, grocery",Groceries\n'
      '2026-01-01,-80,"Market, grocery",Groceries\n'
      '2026-02-30,23,Invalid,Other',
    );
    final preview = file.preview(
      account: account,
      dateColumn: 0,
      amountColumn: 1,
      titleColumn: 2,
      categoryColumn: 3,
      dateFormat: 'yyyy-MM-dd',
      categories: ['Groceries'],
      existing: [],
      today: DateTime(2026, 11, 25),
    );
    expect(preview.ready.single.title, 'Market, grocery');
    expect(preview.ready.single.minor, 8000);
    expect(preview.ready.single.category, 'Groceries');
    expect(preview.duplicates, 1);
    expect(preview.errors.single.row, 4);
  });

  test(
    'a concurrent or repeated import commits the transaction only once',
    () async {
      final repository = LedgerRepository(
        LedgerDatabase(NativeDatabase.memory()),
      );
      addTearDown(repository.db.close);
      final id = await repository.addAccount(
        'Checking',
        'MAD',
        AccountKind.checking,
        500000,
      );
      final today = DateTime.now();
      final result =
          CsvLedgerFile.parse('Date,Amount,Name\n${dateKey(today)},-80,Market')
              .preview(
                account: LedgerAccount(
                  id,
                  'Checking',
                  'MAD',
                  AccountKind.checking,
                  500000,
                ),
                dateColumn: 0,
                amountColumn: 1,
                titleColumn: 2,
                dateFormat: 'yyyy-MM-dd',
                categories: [],
                existing: [],
                today: today,
              );
      final counts = await Future.wait([
        repository.importEntries(result.ready),
        repository.importEntries(result.ready),
      ]);
      expect(counts.reduce((a, b) => a + b), 1);
      expect((await repository.watch().first).summary(today).cash, 492000);
    },
  );
}
