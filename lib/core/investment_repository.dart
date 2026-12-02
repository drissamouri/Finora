import 'package:drift/drift.dart';

import 'database.dart';
import 'finora_data.dart';
import 'money.dart';
import 'repository.dart';

enum HoldingKind {
  stock('Stock'),
  etf('ETF'),
  fund('Mutual fund'),
  crypto('Cryptocurrency'),
  fixedIncome('Fixed income'),
  other('Other');

  const HoldingKind(this.label);
  final String label;
}

class Investment {
  const Investment(this.holding, this.history);
  final HoldingRow holding;
  final List<ValuationRow> history;
  ValuationRow? get latest => history.firstOrNull;
  int? get gain =>
      latest == null ? null : latest!.minor - holding.cost - holding.fees;
}

String investmentQuantity(String input) {
  final value = input.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,12}(?:\.\d{1,12})?$').hasMatch(value) ||
      !RegExp(r'[1-9]').hasMatch(value)) {
    throw const FormatException(
      'Enter a positive quantity with up to 12 decimal places.',
    );
  }
  return value;
}

class InvestmentRepository {
  InvestmentRepository(this.db);
  final LedgerDatabase db;

  Stream<List<Investment>> watch() => db
      .customSelect(
        'SELECT 1 AS portfolio_refresh',
        readsFrom: {db.holdings, db.valuations},
      )
      .watch()
      .asyncMap(
        (_) => db.transaction(() async {
          final holdings = await (db.select(
            db.holdings,
          )..orderBy([(row) => OrderingTerm.asc(row.name)])).get();
          final valuations = await (db.select(
            db.valuations,
          )..orderBy([(row) => OrderingTerm.desc(row.assessedOn)])).get();
          final byHolding = <String, List<ValuationRow>>{};
          for (final item in valuations) {
            (byHolding[item.holdingId] ??= []).add(item);
          }
          return [
            for (final holding in holdings)
              Investment(holding, byHolding[holding.id] ?? const []),
          ];
        }),
      );

  Future<void> saveHolding(
    String name,
    HoldingKind kind,
    String currency,
    String quantity,
    int cost,
    int fees,
    DateTime date, {
    String? id,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty ||
        clean.length > 120 ||
        !currencyDigits.containsKey(currency) ||
        cost < 0 ||
        fees < 0 ||
        !validMinor(cost) ||
        !validMinor(fees) ||
        dayOnly(date).isAfter(dayOnly(DateTime.now()))) {
      throw ArgumentError(
        'Enter a valid name, purchase date, and nonnegative purchase amounts.',
      );
    }
    final normalized = investmentQuantity(quantity);
    await db.transaction(() async {
      if (id != null) {
        final oldest =
            await (db.select(db.valuations)
                  ..where((row) => row.holdingId.equals(id))
                  ..orderBy([(row) => OrderingTerm.asc(row.assessedOn)])
                  ..limit(1))
                .getSingleOrNull();
        if (oldest != null && dateKey(date).compareTo(oldest.assessedOn) > 0) {
          throw ArgumentError(
            'The purchase date must be on or before its first valuation.',
          );
        }
      }
      await db
          .into(db.holdings)
          .insertOnConflictUpdate(
            HoldingRow(
              id: id ?? newId.v4(),
              name: clean,
              kind: kind.name,
              currency: currency,
              quantity: normalized,
              cost: cost,
              fees: fees,
              purchasedOn: dateKey(date),
            ),
          );
    });
  }

  Future<void> saveValuation(String id, int minor, DateTime date) =>
      db.transaction(() async {
        final holding = await (db.select(
          db.holdings,
        )..where((row) => row.id.equals(id))).getSingleOrNull();
        if (holding == null ||
            minor < 0 ||
            !validMinor(minor) ||
            dateKey(date).compareTo(holding.purchasedOn) < 0 ||
            dayOnly(date).isAfter(dayOnly(DateTime.now()))) {
          throw ArgumentError(
            'Enter a nonnegative value and a date between purchase and today.',
          );
        }
        await db
            .into(db.valuations)
            .insertOnConflictUpdate(
              ValuationRow(
                holdingId: id,
                assessedOn: dateKey(date),
                minor: minor,
              ),
            );
      });
}
