import 'package:csv/csv.dart';
import 'package:intl/intl.dart';

import 'finora_data.dart';
import 'money.dart';
import 'repository.dart';

class CsvLedgerFile {
  const CsvLedgerFile._(this.headers, this.rows);
  final List<String> headers;
  final List<List<String>> rows;

  factory CsvLedgerFile.parse(String text) {
    final records = Csv(dynamicTyping: false).decode(text);
    if (records.length < 2 ||
        records.length > 5001 ||
        records.first.length < 2 ||
        records.first.length > 80) {
      throw const FormatException(
        'Choose a CSV with a header, at least two columns, and up to 5,000 transactions.',
      );
    }
    List<String> cells(List<dynamic> row) =>
        row.map((value) => value.toString().trim()).toList();
    return CsvLedgerFile._(
      cells(records.first),
      records.skip(1).map(cells).toList(),
    );
  }

  CsvImportPreview preview({
    required LedgerAccount account,
    required int dateColumn,
    required int amountColumn,
    required String dateFormat,
    required List<String> categories,
    required Iterable<Entry> existing,
    required DateTime today,
    int? titleColumn,
    int? kindColumn,
    int? categoryColumn,
    int? currencyColumn,
    String? fallbackCategory,
    bool positiveIsIncome = true,
  }) {
    if (dateColumn == amountColumn) {
      throw const FormatException('Choose different date and amount columns.');
    }
    final parser = DateFormat(dateFormat);
    final known = {
      for (final category in categories) category.toLowerCase(): category,
    };
    final seen = existing.map(entryFingerprint).toSet();
    final ready = <Entry>[];
    final errors = <({int row, String why})>[];
    var duplicates = 0;
    final through = dayOnly(today);
    for (final (offset, fields) in rows.indexed) {
      if (fields.every((value) => value.isEmpty)) continue;
      String read(int? index) =>
          index == null || index >= fields.length ? '' : fields[index];
      try {
        final date = parser.parseStrict(read(dateColumn));
        if (date.isAfter(through) || date.year < 1900) {
          throw const FormatException(
            'Choose a posting date from 1900 through today.',
          );
        }
        final currency = read(currencyColumn).toUpperCase();
        if (currency.isNotEmpty && currency != account.currency) {
          throw const FormatException(
            'The currency does not match the selected account.',
          );
        }
        final amount = parseMinor(read(amountColumn), account.currency);
        if (amount == 0) throw const FormatException('Amount must be nonzero.');
        final kind = switch (read(kindColumn).toLowerCase()) {
          '' =>
            (amount > 0) == positiveIsIncome
                ? EntryKind.income
                : EntryKind.expense,
          'income' || 'credit' || 'deposit' => EntryKind.income,
          'expense' || 'debit' || 'withdrawal' => EntryKind.expense,
          'refund' => EntryKind.refund,
          _ => throw const FormatException(
            'Use income, expense, or refund in the type column.',
          ),
        };
        final name = read(titleColumn);
        if (name.length > 120) {
          throw const FormatException('Description exceeds 120 characters.');
        }
        final entry = Entry(
          id: newId.v4(),
          accountId: account.id,
          kind: kind,
          minor: amount.abs(),
          date: date,
          title: name.isEmpty ? kind.label : name,
          category:
              known[read(categoryColumn).toLowerCase()] ?? fallbackCategory,
        );
        if (seen.add(entryFingerprint(entry))) {
          ready.add(entry);
        } else {
          duplicates++;
        }
      } on FormatException catch (error) {
        errors.add((row: offset + 2, why: error.message));
      }
    }
    return CsvImportPreview(ready, duplicates, errors);
  }
}

class CsvImportPreview {
  const CsvImportPreview(this.ready, this.duplicates, this.errors);
  final List<Entry> ready;
  final int duplicates;
  final List<({int row, String why})> errors;
}
