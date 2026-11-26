import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';

import 'database.dart';
import 'exchange_rates.dart';
import 'investment_repository.dart';
import 'ledger.dart';
import 'money.dart';
import 'planning.dart';
import 'recurring_repository.dart';

const maxBackupBytes = 32 * 1024 * 1024;
const _header = [71, 76, 66, 49]; // GLB1

class LedgerBackup {
  LedgerBackup(this.db);
  final LedgerDatabase db;

  List<_BackupTable> get _tables => [
    _BackupTable.of(db, db.accounts, AccountRow.fromJson),
    _BackupTable.of(db, db.categories, CategoryRow.fromJson),
    _BackupTable.of(db, db.entries, EntryRow.fromJson),
    _BackupTable.of(db, db.entrySplits, SplitRow.fromJson),
    _BackupTable.of(db, db.budgets, BudgetRow.fromJson),
    _BackupTable.of(db, db.goals, GoalRow.fromJson),
    _BackupTable.of(db, db.goalContributions, ContributionRow.fromJson),
    _BackupTable.of(db, db.preferences, PreferenceRow.fromJson),
    _BackupTable.of(db, db.auditEntries, AuditRow.fromJson),
    _BackupTable.of(db, db.recurringRules, RecurringRuleRow.fromJson, since: 2),
    _BackupTable.of(
      db,
      db.recurringOccurrences,
      OccurrenceRow.fromJson,
      since: 2,
    ),
    _BackupTable.of(db, db.holdings, HoldingRow.fromJson, since: 3),
    _BackupTable.of(db, db.valuations, ValuationRow.fromJson, since: 3),
    _BackupTable.of(
      db,
      db.exchangeRatesTable,
      ExchangeRateRow.fromJson,
      since: 4,
    ),
  ];

  Future<Map<String, Object>> exportData() => db.transaction(
    () async => {
      'schema': db.schemaVersion,
      'tables': {for (final table in _tables) table.name: await table.read()},
    },
  );

  Future<Uint8List> create(String password) async {
    if (password.length < 12) {
      throw const FormatException(
        'Use a backup password with at least 12 characters.',
      );
    }
    final payload = jsonEncode(await exportData());
    return _encryptInBackground(payload, password);
  }

  Future<void> restore(Uint8List bytes, String password) async {
    final data = await _decryptInBackground(bytes, password);
    final version = data['schema'];
    if (version is! int ||
        version < 1 ||
        version > db.schemaVersion ||
        data['tables'] is! Map<String, dynamic>) {
      throw const FormatException('This backup version is unsupported.');
    }
    final tables = data['tables'] as Map<String, dynamic>;
    final descriptors = _tables;
    final rows = <String, List<Map<String, dynamic>>>{};
    try {
      for (final table in descriptors) {
        rows[table.name] = table.since > version
            ? []
            : (tables[table.name] as List<dynamic>)
                  .cast<Map<String, dynamic>>();
      }
      _validate(rows);
    } catch (_) {
      throw const FormatException(
        'The backup contains invalid ledger records.',
      );
    }
    await db.transaction(() async {
      for (final table in descriptors.reversed) {
        await table.clear();
      }
      for (final table in descriptors) {
        await table.insert(rows[table.name]!);
      }
    });
  }

  void _validate(Map<String, List<Map<String, dynamic>>> rows) {
    final accounts = {
      for (final value in rows[db.accounts.actualTableName]!)
        value['id'] as String: AccountRow.fromJson(value),
    };
    for (final account in accounts.values) {
      final kind = AccountKind.values.byName(account.kind);
      if (!currencyDigits.containsKey(account.currency) ||
          !validMinor(account.opening) ||
          (kind.isLiability && account.opening > 0)) {
        throw const FormatException('Invalid account.');
      }
    }
    final splits = <String, List<SplitRow>>{};
    for (final value in rows[db.entrySplits.actualTableName]!) {
      final row = SplitRow.fromJson(value);
      if (row.minor <= 0 || !validMinor(row.minor)) {
        throw const FormatException('Invalid category split.');
      }
      (splits[row.entryId] ??= []).add(row);
    }
    for (final value in rows[db.entries.actualTableName]!) {
      final row = EntryRow.fromJson(value);
      final kind = EntryKind.values.byName(row.kind);
      final source = accounts[row.accountId];
      final destination = accounts[row.destinationId];
      final categories = splits[row.id];
      DateTime.parse(row.postedOn);
      if (!validMinor(row.minor) ||
          row.minor == 0 ||
          (kind != EntryKind.adjustment && row.minor < 0) ||
          source == null ||
          (kind.requiresDestination && destination == null) ||
          (row.destinationId != null &&
              (destination == null ||
                  !kind.acceptsDestination ||
                  destination.id == source.id)) ||
          !validDestinationMinor(
            kind,
            source.currency,
            destination?.currency,
            row.destinationMinor,
          )) {
        throw const FormatException('Invalid transaction.');
      }
      if (kind == EntryKind.debtPayment &&
          (destination == null ||
              !AccountKind.values.byName(destination.kind).isLiability ||
              AccountKind.values.byName(source.kind).isLiability)) {
        throw const FormatException('Invalid debt payment.');
      }
      if (categories != null &&
          (!kind.affectsSpending ||
              row.category != null ||
              categories.fold(
                    BigInt.zero,
                    (total, split) => total + BigInt.from(split.minor),
                  ) !=
                  BigInt.from(row.minor))) {
        throw const FormatException('Invalid category splits.');
      }
    }
    for (final value in rows[db.budgets.actualTableName]!) {
      final row = BudgetRow.fromJson(value);
      if (row.limit <= 0 ||
          !validMinor(row.limit) ||
          !currencyDigits.containsKey(row.currency)) {
        throw const FormatException('Invalid budget.');
      }
      DateTime.parse(row.month);
    }
    final goals = {
      for (final value in rows[db.goals.actualTableName]!)
        value['id'] as String: GoalRow.fromJson(value),
    };
    for (final row in goals.values) {
      if (row.target <= 0 ||
          !validMinor(row.target) ||
          !currencyDigits.containsKey(row.currency)) {
        throw const FormatException('Invalid savings goal.');
      }
      if (row.due != null) DateTime.parse(row.due!);
    }
    final allocated = <String, BigInt>{};
    for (final value in rows[db.goalContributions.actualTableName]!) {
      final row = ContributionRow.fromJson(value);
      DateTime.parse(row.postedOn);
      if (!validMinor(row.minor) || row.minor == 0) {
        throw const FormatException('Invalid contribution.');
      }
      allocated.update(
        row.goalId,
        (total) => total + BigInt.from(row.minor),
        ifAbsent: () => BigInt.from(row.minor),
      );
    }
    if (allocated.values.any(
      (total) => total.isNegative || total > BigInt.from(maxMinor),
    )) {
      throw const FormatException('Invalid goal allocation balance.');
    }
    for (final value in rows[db.recurringRules.actualTableName]!) {
      final row = RecurringRuleRow.fromJson(value);
      final rule = ScheduledRule.fromRow(row);
      final kind = rule.kind;
      final source = accounts[row.accountId];
      final destination = accounts[row.destinationId];
      final goal = goals[row.goalId];
      if (row.minor <= 0 ||
          !validMinor(row.minor) ||
          row.interval < 1 ||
          row.interval > 3650 ||
          !validScheduledKind(kind, row.subscription) ||
          !validScheduledSplits(rule) ||
          source == null ||
          (row.destinationId != null &&
              (destination == null || source.id == destination.id)) ||
          (kind.requiresDestination != (destination != null)) ||
          !validDestinationMinor(
            kind,
            source.currency,
            destination?.currency,
            row.destinationMinor,
          ) ||
          (row.goalId != null &&
              (goal == null ||
                  kind != EntryKind.transfer ||
                  !rule.autoPost ||
                  rule.schedule.cadence != Cadence.monthly ||
                  goal.currency != source.currency ||
                  goal.currency != destination?.currency ||
                  destination?.kind != AccountKind.savings.name))) {
        throw const FormatException('Invalid recurring rule.');
      }
    }
    for (final value in rows[db.recurringOccurrences.actualTableName]!) {
      DateTime.parse(OccurrenceRow.fromJson(value).postedOn);
    }
    final holdings = {
      for (final value in rows[db.holdings.actualTableName]!)
        value['id'] as String: HoldingRow.fromJson(value),
    };
    for (final row in holdings.values) {
      HoldingKind.values.byName(row.kind);
      investmentQuantity(row.quantity);
      DateTime.parse(row.purchasedOn);
      if (!currencyDigits.containsKey(row.currency) ||
          row.cost < 0 ||
          row.fees < 0 ||
          !validMinor(row.cost) ||
          !validMinor(row.fees)) {
        throw const FormatException('Invalid holding.');
      }
    }
    for (final value in rows[db.valuations.actualTableName]!) {
      final row = ValuationRow.fromJson(value);
      final date = DateTime.parse(row.assessedOn);
      final holding = holdings[row.holdingId];
      if (holding == null ||
          row.minor < 0 ||
          !validMinor(row.minor) ||
          date.isBefore(DateTime.parse(holding.purchasedOn))) {
        throw const FormatException('Invalid valuation.');
      }
    }
    for (final value in rows[db.preferences.actualTableName]!) {
      final row = PreferenceRow.fromJson(value);
      if (row.key == 'currency' && !currencyDigits.containsKey(row.value)) {
        throw const FormatException('Invalid reporting currency.');
      }
    }
    final rateIds = <String>{};
    for (final value in rows[db.exchangeRatesTable.actualTableName]!) {
      final row = ExchangeRateRow.fromJson(value);
      final rate = ExchangeRate(
        row.base,
        row.quote,
        DateTime.parse(row.effectiveOn),
        row.rate,
      );
      if (row.id != rate.id ||
          row.effectiveOn != dateKey(rate.effectiveOn) ||
          !rateIds.add(row.id)) {
        throw const FormatException('Invalid exchange rate.');
      }
    }
  }
}

class _BackupTable {
  _BackupTable(this.name, this.since, this.read, this.clear, this.insert);
  final String name;
  final int since;
  final Future<List<Map<String, dynamic>>> Function() read;
  final Future<void> Function() clear;
  final Future<void> Function(List<Map<String, dynamic>>) insert;

  static _BackupTable of<T extends Table, D extends DataClass>(
    LedgerDatabase db,
    TableInfo<T, D> table,
    D Function(Map<String, dynamic>) decode, {
    int since = 1,
  }) => _BackupTable(
    table.actualTableName,
    since,
    () async =>
        (await db.select(table).get()).map((row) => row.toJson()).toList(),
    () async {
      await db.delete(table).go();
    },
    (rows) => db.batch(
      (batch) => batch.insertAll(
        table,
        rows.map((row) => decode(row) as Insertable<D>).toList(),
      ),
    ),
  );
}

Future<Uint8List> _encryptInBackground(String payload, String password) =>
    Isolate.run(() => _encrypt(payload, password));

Future<Map<String, dynamic>> _decryptInBackground(
  Uint8List bytes,
  String password,
) => Isolate.run(() => _decrypt(bytes, password));

Future<SecretKey> _derive(String password, List<int> salt) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: 600000,
  bits: 256,
).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

Future<Uint8List> _encrypt(String payload, String password) async {
  final cleartext = utf8.encode(payload);
  if (cleartext.length + 48 > maxBackupBytes) {
    throw const FormatException(
      'The ledger exceeds the current backup size limit.',
    );
  }
  final random = Random.secure();
  final salt = List<int>.generate(16, (_) => random.nextInt(256));
  final cipher = AesGcm.with256bits();
  final box = await cipher.encrypt(
    cleartext,
    secretKey: await _derive(password, salt),
    nonce: cipher.newNonce(),
    aad: _header,
  );
  final output = BytesBuilder(copy: false)
    ..add(_header)
    ..add(salt)
    ..add(box.nonce)
    ..add(box.cipherText)
    ..add(box.mac.bytes);
  return output.takeBytes();
}

Future<Map<String, dynamic>> _decrypt(Uint8List bytes, String password) async {
  if (bytes.length < 48 ||
      bytes.length > maxBackupBytes ||
      !_header.indexed.every((part) => bytes[part.$1] == part.$2)) {
    throw const FormatException('Choose a valid Finora backup.');
  }
  final salt = bytes.sublist(4, 20);
  final box = SecretBox.fromConcatenation(
    bytes.sublist(20),
    nonceLength: 12,
    macLength: 16,
  );
  try {
    final cleartext = await AesGcm.with256bits().decrypt(
      box,
      secretKey: await _derive(password, salt),
      aad: _header,
    );
    final content = jsonDecode(utf8.decode(cleartext));
    if (content is! Map<String, dynamic>) {
      throw const FormatException('Invalid backup data.');
    }
    return content;
  } on SecretBoxAuthenticationError {
    throw const FormatException(
      'The password is incorrect or the backup is damaged.',
    );
  }
}
