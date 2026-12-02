import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'currency_reporting.dart';
import 'database.dart';
import 'exchange_rates.dart';
import 'finora_data.dart';
import 'money.dart';

const newId = Uuid();
const builtInCategories = [
  'Groceries',
  'Dining',
  'Housing',
  'Utilities',
  'Transport',
  'Health',
  'Shopping',
  'Travel',
  'Entertainment',
  'Subscriptions',
  'Interest',
  'Salary',
  'Other income',
  'Uncategorized',
];

class LedgerSnapshot {
  const LedgerSnapshot(
    this.accounts,
    this.entries,
    this.categories,
    this.budgets,
    this.goals,
    this.preferences,
    this.contributions, [
    this.exchangeRates = const [],
  ]);
  final List<LedgerAccount> accounts;
  final List<Entry> entries;
  final List<String> categories;
  final List<LedgerBudget> budgets;
  final List<LedgerGoal> goals;
  final Map<String, String> preferences;
  final List<ContributionRow> contributions;
  final List<ExchangeRate> exchangeRates;
  ExchangeRates get rates => ExchangeRates(exchangeRates);
  String get currency => preferences['currency'] ?? 'MAD';
  bool get initialized => preferences['initialized'] == 'true';

  Iterable<LedgerAccount> get standaloneAccounts {
    final goalSavings = {for (final goal in goals) goal.savingsAccountId};
    return accounts.where((account) => !goalSavings.contains(account.id));
  }

  Iterable<LedgerAccount> get activeAccounts =>
      standaloneAccounts.where((account) => !account.archived);

  LedgerSummary summary(DateTime now, {String? currency}) =>
      LedgerSummary.calculate(
        accounts,
        entries,
        currency: currency ?? this.currency,
        month: now,
        through: now,
      );

  CurrencyReport currencyReport(DateTime through, {String? currency}) =>
      calculateCurrencyReport(
        accounts,
        entries,
        currency: currency ?? this.currency,
        rates: rates,
        balanceAccounts: standaloneAccounts,
        start: monthOnly(through),
        through: through,
      );

  Iterable<LedgerBudget> budgetsFor(DateTime month) => budgets.where(
    (budget) =>
        budget.currency == currency &&
        monthKey(budget.month) == monthKey(month),
  );
}

class LedgerRepository {
  LedgerRepository(this.db);
  final LedgerDatabase db;

  Stream<LedgerSnapshot> watch() => db
      .customSelect(
        'SELECT 1 AS ledger_refresh',
        readsFrom: {
          db.accounts,
          db.entries,
          db.categories,
          db.entrySplits,
          db.budgets,
          db.goals,
          db.goalContributions,
          db.preferences,
          db.exchangeRatesTable,
          db.recurringRules,
          db.recurringOccurrences,
        },
      )
      .watch()
      .asyncMap((_) => db.transaction(_read));

  Future<LedgerSnapshot> read() => db.transaction(_read);

  Future<LedgerSnapshot> _read() async {
    final accountRows =
        await (db.select(db.accounts)..orderBy([
              (row) => OrderingTerm.asc(row.createdAt),
              (row) => OrderingTerm.asc(row.id),
            ]))
            .get();
    final entryRows =
        await (db.select(db.entries)..orderBy([
              (row) => OrderingTerm.desc(row.postedOn),
              (row) => OrderingTerm.desc(row.createdAt),
            ]))
            .get();
    final splitRows = await (db.select(
      db.entrySplits,
    )..orderBy([(row) => OrderingTerm.asc(row.position)])).get();
    final categoryRows = await db.select(db.categories).get();
    final budgetRows = await (db.select(
      db.budgets,
    )..orderBy([(row) => OrderingTerm.asc(row.category)])).get();
    final goalRows = await (db.select(
      db.goals,
    )..orderBy([(row) => OrderingTerm.asc(row.createdAt)])).get();
    final contributionRows = await (db.select(
      db.goalContributions,
    )..orderBy([(row) => OrderingTerm.desc(row.postedOn)])).get();
    final preferenceRows = await db.select(db.preferences).get();
    final rateRows =
        await (db.select(db.exchangeRatesTable)..orderBy([
              (row) => OrderingTerm.desc(row.effectiveOn),
              (row) => OrderingTerm.asc(row.id),
            ]))
            .get();
    final splits = <String, List<Split>>{};
    for (final row in splitRows) {
      (splits[row.entryId] ??= []).add(Split(row.category, row.minor));
    }
    final allocated = <String, int>{};
    for (final row in contributionRows) {
      allocated.update(
        row.goalId,
        (total) => total + row.minor,
        ifAbsent: () => row.minor,
      );
    }
    final accounts = accountRows
        .map(
          (row) => LedgerAccount(
            row.id,
            row.name,
            row.currency,
            AccountKind.values.byName(row.kind),
            row.opening,
            archived: row.archived,
            notes: row.notes,
            openedOn: row.createdAt.toLocal(),
          ),
        )
        .toList();
    final funding = await (db.select(
      db.recurringRules,
    )..where((rule) => rule.goalId.isNotNull())).get();
    final fundingByGoal = {for (final rule in funding) rule.goalId!: rule};
    final fundingIds = funding.map((rule) => rule.id).toList();
    final protectedEntries = fundingIds.isEmpty
        ? const <String?>{}
        : {
            for (final item in await (db.select(
              db.recurringOccurrences,
            )..where((row) => row.ruleId.isIn(fundingIds))).get())
              item.entryId,
          };
    final entries = entryRows
        .map(
          (row) => Entry(
            id: row.id,
            accountId: row.accountId,
            kind: EntryKind.values.byName(row.kind),
            minor: row.minor,
            date: DateTime.parse(row.postedOn),
            title: row.title,
            destinationId: row.destinationId,
            destinationMinor: row.destinationMinor,
            category: row.category,
            notes: row.notes,
            splits: splits[row.id] ?? const [],
            goalFunding: protectedEntries.contains(row.id),
          ),
        )
        .toList();
    if (funding.isNotEmpty) {
      final balances = accountBalances(accounts, entries, DateTime.now());
      for (final rule in fundingByGoal.values) {
        final balance = balances[rule.destinationId] ?? BigInt.zero;
        allocated[rule.goalId!] = balance.isNegative
            ? 0
            : balance > BigInt.from(maxMinor)
            ? maxMinor
            : balance.toInt();
      }
    }
    return LedgerSnapshot(
      accounts,
      entries,
      ({
        ...builtInCategories,
        ...categoryRows.map((row) => row.name),
      }..remove(overallCategory)).toList()..sort(),
      budgetRows
          .map(
            (row) => LedgerBudget(
              row.currency,
              row.category,
              DateTime.parse(row.month),
              row.limit,
            ),
          )
          .toList(),
      goalRows
          .map(
            (row) => LedgerGoal(
              row.id,
              row.name,
              row.currency,
              row.target,
              allocated[row.id] ?? 0,
              row.due == null ? null : DateTime.parse(row.due!),
              savingsAccountId: fundingByGoal[row.id]?.destinationId,
            ),
          )
          .toList(),
      {for (final row in preferenceRows) row.key: row.value},
      contributionRows,
      [for (final row in rateRows) _exchangeRate(row)],
    );
  }

  Future<void> savePreference(String key, String value) => db
      .into(db.preferences)
      .insertOnConflictUpdate(PreferenceRow(key: key, value: value));

  Future<void> saveExchangeRate(ExchangeRate rate) => db.transaction(() async {
    final previous = await (db.select(
      db.exchangeRatesTable,
    )..where((row) => row.id.equals(rate.id))).getSingleOrNull();
    if (previous != null &&
        previous.base == rate.base &&
        previous.quote == rate.quote &&
        previous.rate == rate.rate) {
      return;
    }
    await db
        .into(db.exchangeRatesTable)
        .insertOnConflictUpdate(
          ExchangeRateRow(
            id: rate.id,
            base: rate.base,
            quote: rate.quote,
            effectiveOn: dateKey(rate.effectiveOn),
            rate: rate.rate,
          ),
        );
    await _audit(
      rate.id,
      previous == null ? 'Exchange rate added' : 'Exchange rate updated',
      previous == null
          ? rate.description
          : '${_exchangeRate(previous).description} → ${rate.description}',
    );
  });

  Future<void> deleteExchangeRate(ExchangeRate rate) =>
      db.transaction(() async {
        final previous = await (db.select(
          db.exchangeRatesTable,
        )..where((row) => row.id.equals(rate.id))).getSingleOrNull();
        if (previous == null) return;
        await (db.delete(
          db.exchangeRatesTable,
        )..where((row) => row.id.equals(rate.id))).go();
        await _audit(
          rate.id,
          'Exchange rate removed',
          _exchangeRate(previous).description,
        );
      });

  ExchangeRate _exchangeRate(ExchangeRateRow row) => ExchangeRate(
    row.base,
    row.quote,
    DateTime.parse(row.effectiveOn),
    row.rate,
  );

  Future<void> initialize(
    String currency,
    String theme, {
    String? account,
    int opening = 0,
  }) async {
    _requireCurrency(currency);
    await db.transaction(() async {
      final initialized = await (db.select(
        db.preferences,
      )..where((row) => row.key.equals('initialized'))).getSingleOrNull();
      if (initialized != null) return;
      if (account != null && account.trim().isNotEmpty) {
        await addAccount(account, currency, AccountKind.checking, opening);
      }
      await savePreference('currency', currency);
      await savePreference('theme', theme);
      await savePreference('initialized', 'true');
    });
  }

  Future<void> resetLedger() => db.transaction(() async {
    await db.delete(db.recurringOccurrences).go();
    await db.delete(db.recurringRules).go();
    await db.delete(db.goalContributions).go();
    await db.delete(db.goals).go();
    await db.delete(db.entrySplits).go();
    await db.delete(db.entries).go();
    await db.delete(db.budgets).go();
    await db.delete(db.accounts).go();
    await db.delete(db.categories).go();
    await db.delete(db.valuations).go();
    await db.delete(db.holdings).go();
    await db.delete(db.exchangeRatesTable).go();
    await db.delete(db.auditEntries).go();
    await db.delete(db.preferences).go();
  });

  Future<String> addAccount(
    String name,
    String currency,
    AccountKind kind,
    int opening, {
    String notes = '',
  }) async {
    _requireCurrency(currency);
    if (!validMinor(opening) || (kind.isLiability && opening > 0)) {
      throw ArgumentError('Enter a valid opening balance.');
    }
    final id = newId.v4();
    await db
        .into(db.accounts)
        .insert(
          AccountRow(
            id: id,
            name: _name(name),
            currency: currency,
            kind: kind.name,
            opening: opening,
            notes: notes.trim(),
            archived: false,
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<void> updateAccount(
    String id,
    String name,
    String notes, {
    required bool archived,
  }) async {
    final affected =
        await (db.update(db.accounts)..where((row) => row.id.equals(id))).write(
          AccountsCompanion(
            name: Value(_name(name)),
            notes: Value(notes.trim()),
            archived: Value(archived),
          ),
        );
    if (affected != 1) throw ArgumentError('The account is unavailable.');
  }

  Future<void> deleteAccount(String id) => db.transaction(() async {
    final rules =
        await (db.select(db.recurringRules)..where(
              (row) => row.accountId.equals(id) | row.destinationId.equals(id),
            ))
            .get();
    final linkedGoals = {
      for (final rule in rules)
        if (rule.goalId != null) rule.goalId!: rule.destinationId,
    };
    final removedEntries = db.selectOnly(db.entries)
      ..addColumns([db.entries.id])
      ..where(
        db.entries.accountId.equals(id) | db.entries.destinationId.equals(id),
      );
    await (db.delete(db.auditEntries)..where(
          (row) =>
              row.entityId.equals(id) | row.entityId.isInQuery(removedEntries),
        ))
        .go();
    if (rules.isNotEmpty) {
      await (db.delete(
        db.recurringRules,
      )..where((row) => row.id.isIn(rules.map((rule) => rule.id)))).go();
    }
    await (db.delete(db.entries)..where(
          (row) => row.accountId.equals(id) | row.destinationId.equals(id),
        ))
        .go();
    await (db.delete(db.accounts)..where((row) => row.id.equals(id))).go();
    await (db.delete(
          db.preferences,
        )..where((row) => row.key.equals('lastAccount') & row.value.equals(id)))
        .go();
    if (linkedGoals.isNotEmpty) {
      final today = DateTime.now();
      final ledger = await _read();
      final balances = accountBalances(ledger.accounts, ledger.entries, today);
      await (db.delete(
        db.goalContributions,
      )..where((row) => row.goalId.isIn(linkedGoals.keys))).go();
      for (final goal in linkedGoals.entries) {
        final balance = balances[goal.value] ?? BigInt.zero;
        if (balance > BigInt.zero) {
          await contribute(
            goal.key,
            balance > BigInt.from(maxMinor) ? maxMinor : balance.toInt(),
            today,
          );
        }
      }
    }
  });

  Future<void> addCategory(String name) async {
    final clean = _name(name);
    final names = [
      ...builtInCategories,
      overallCategory,
      ...(await db.select(db.categories).get()).map((row) => row.name),
    ];
    if (names.any((item) => item.toLowerCase() == clean.toLowerCase())) {
      throw ArgumentError('That category already exists.');
    }
    await _storeCategory(clean);
  }

  Future<void> _storeCategory(String name) async {
    await db
        .into(db.categories)
        .insert(CategoryRow(name: name), mode: InsertMode.insertOrIgnore);
  }

  Future<void> saveEntry(Entry entry) => db.transaction(() async {
    final title = _name(entry.title);
    if (!validMinor(entry.minor) ||
        entry.minor == 0 ||
        (entry.kind != EntryKind.adjustment && entry.minor < 0)) {
      throw ArgumentError('Enter a valid transaction amount.');
    }
    if (dayOnly(entry.date).isAfter(dayOnly(DateTime.now()))) {
      throw ArgumentError('Choose today or an earlier posting date.');
    }
    final previous = await (db.select(
      db.entries,
    )..where((row) => row.id.equals(entry.id))).getSingleOrNull();
    if (previous != null) await _checkGoalFunding(entry.id);
    final source = await (db.select(
      db.accounts,
    )..where((row) => row.id.equals(entry.accountId))).getSingleOrNull();
    if (source == null ||
        (source.archived && previous?.accountId != source.id)) {
      throw ArgumentError('Choose an active account.');
    }
    final destinationId = entry.destinationId;
    final destinationMinor = entry.destinationMinor;
    if (destinationId == null && entry.kind.requiresDestination) {
      throw ArgumentError('Choose a destination account.');
    }
    if (destinationId == null && destinationMinor != null) {
      throw ArgumentError('Choose an account for the received amount.');
    }
    if (destinationId != null) {
      if (!entry.kind.acceptsDestination || source.id == destinationId) {
        throw ArgumentError('Choose a different destination account.');
      }
      final destination = await (db.select(
        db.accounts,
      )..where((row) => row.id.equals(destinationId))).getSingleOrNull();
      if (destination == null ||
          (destination.archived && previous?.destinationId != destination.id)) {
        throw ArgumentError('Choose an active destination account.');
      }
      if (!validDestinationMinor(
        entry.kind,
        source.currency,
        destination.currency,
        destinationMinor,
      )) {
        throw ArgumentError(
          source.currency == destination.currency
              ? 'Use one amount for accounts in the same currency.'
              : entry.kind != EntryKind.transfer
              ? 'Choose accounts in the same currency for this transaction type.'
              : 'Enter the amount received in ${destination.currency}.',
        );
      }
      if (entry.kind == EntryKind.debtPayment &&
          (!AccountKind.values.byName(destination.kind).isLiability ||
              AccountKind.values.byName(source.kind).isLiability)) {
        throw ArgumentError(
          'Choose a funding account and a liability account.',
        );
      }
    }
    if (entry.splits.isNotEmpty) {
      final total = entry.splits.fold(
        BigInt.zero,
        (sum, split) => sum + BigInt.from(split.minor),
      );
      if (!entry.kind.affectsSpending ||
          entry.category != null ||
          entry.splits.any((split) => split.minor <= 0) ||
          total != BigInt.from(entry.minor)) {
        throw ArgumentError(
          'Positive splits must add up to the transaction amount.',
        );
      }
    }
    final category = entry.category == null ? null : _name(entry.category!);
    if (category == overallCategory ||
        entry.splits.any((item) => item.category.trim() == overallCategory)) {
      throw ArgumentError('Choose a transaction category.');
    }
    if (category != null) await _storeCategory(category);
    for (final split in entry.splits) {
      await _storeCategory(_name(split.category));
    }
    final now = DateTime.now().toUtc();
    await db
        .into(db.entries)
        .insertOnConflictUpdate(
          EntryRow(
            id: entry.id,
            accountId: source.id,
            destinationId: destinationId,
            destinationMinor: destinationMinor,
            kind: entry.kind.name,
            category: category,
            title: title,
            notes: entry.notes.trim(),
            postedOn: dateKey(entry.date),
            minor: entry.minor,
            createdAt: previous?.createdAt ?? now,
            modifiedAt: now,
          ),
        );
    await (db.delete(
      db.entrySplits,
    )..where((row) => row.entryId.equals(entry.id))).go();
    await db.batch((batch) {
      batch.insertAll(db.entrySplits, [
        for (final (index, split) in entry.splits.indexed)
          SplitRow(
            entryId: entry.id,
            position: index,
            category: _name(split.category),
            minor: split.minor,
          ),
      ]);
    });
    if (entry.kind == EntryKind.adjustment ||
        previous?.kind == EntryKind.adjustment.name) {
      await _audit(
        entry.id,
        previous == null ? 'Adjustment posted' : 'Adjustment edited',
        '${previous?.minor ?? 0} → ${entry.minor} minor units',
      );
    }
    if (!source.archived) await savePreference('lastAccount', source.id);
  });

  Future<int> importEntries(Iterable<Entry> entries) =>
      db.transaction(() async {
        final seen = (await _read()).entries.map(entryFingerprint).toSet();
        var count = 0;
        for (final entry in entries) {
          if (!seen.add(entryFingerprint(entry))) continue;
          await saveEntry(entry);
          count++;
        }
        return count;
      });

  Future<void> deleteEntry(Entry entry) => db.transaction(() async {
    await _checkGoalFunding(entry.id);
    final deleted = await (db.delete(
      db.entries,
    )..where((row) => row.id.equals(entry.id))).go();
    if (deleted == 1 && entry.kind == EntryKind.adjustment) {
      await _audit(
        entry.id,
        'Adjustment deleted',
        '${entry.minor} minor units',
      );
    }
  });

  Future<void> _checkGoalFunding(String entryId) async {
    final funding = await db
        .customSelect(
          'SELECT 1 FROM recurring_occurrences AS occurrence '
          'JOIN recurring_rules AS rule ON rule.id = occurrence.rule_id '
          'WHERE occurrence.entry_id = ? AND rule.goal_id IS NOT NULL LIMIT 1',
          variables: [Variable(entryId)],
        )
        .getSingleOrNull();
    if (funding != null) {
      throw ArgumentError('Manage this scheduled transfer in Goals.');
    }
  }

  Future<void> _audit(String entityId, String action, String detail) async {
    await db
        .into(db.auditEntries)
        .insert(
          AuditRow(
            id: newId.v4(),
            entityId: entityId,
            action: action,
            detail: detail,
            recordedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> saveBudget(
    String currency,
    String category,
    DateTime month,
    int limit,
  ) => db.transaction(() async {
    _requireCurrency(currency);
    final name = _name(category);
    if (limit <= 0 || limit > maxMinor) {
      throw ArgumentError('Enter a positive spending limit.');
    }
    await _storeCategory(name);
    await db
        .into(db.budgets)
        .insertOnConflictUpdate(
          BudgetRow(
            currency: currency,
            category: name,
            month: monthKey(month),
            limit: limit,
          ),
        );
  });

  Future<void> deleteBudget(LedgerBudget budget) async {
    await (db.delete(db.budgets)..where(
          (row) =>
              row.currency.equals(budget.currency) &
              row.category.equals(budget.category) &
              row.month.equals(monthKey(budget.month)),
        ))
        .go();
  }

  Future<String> addGoal(
    String name,
    String currency,
    int target,
    DateTime? due,
  ) async {
    _requireCurrency(currency);
    _validateGoalTarget(target);
    final id = newId.v4();
    await db
        .into(db.goals)
        .insert(
          GoalRow(
            id: id,
            name: _name(name),
            currency: currency,
            target: target,
            due: due == null ? null : dateKey(due),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<void> updateGoal(
    String id,
    String name,
    int target,
    DateTime? due,
  ) async {
    _validateGoalTarget(target);
    final updated =
        await (db.update(db.goals)..where((row) => row.id.equals(id))).write(
          GoalsCompanion(
            name: Value(_name(name)),
            target: Value(target),
            due: Value(due == null ? null : dateKey(due)),
          ),
        );
    if (updated == 0) throw ArgumentError('This goal no longer exists.');
  }

  static void _validateGoalTarget(int target) {
    if (target <= 0 || target > maxMinor) {
      throw ArgumentError('Enter a positive savings target.');
    }
  }

  Future<void> deleteGoal(String id) => db.transaction(() async {
    await (db.delete(
      db.recurringRules,
    )..where((row) => row.goalId.equals(id))).go();
    await (db.delete(db.goals)..where((row) => row.id.equals(id))).go();
  });

  Future<void> contribute(String id, int amount, DateTime date) =>
      db.transaction(() async {
        if (amount == 0 || !validMinor(amount)) {
          throw ArgumentError('Enter a valid allocation amount.');
        }
        final rows = await (db.select(
          db.goalContributions,
        )..where((row) => row.goalId.equals(id))).get();
        final allocated = rows.fold(
          BigInt.from(amount),
          (total, row) => total + BigInt.from(row.minor),
        );
        if (allocated < BigInt.zero || allocated > BigInt.from(maxMinor)) {
          throw ArgumentError(
            'The allocation must stay between zero and the maximum amount.',
          );
        }
        await db
            .into(db.goalContributions)
            .insert(
              ContributionRow(
                id: newId.v4(),
                goalId: id,
                minor: amount,
                postedOn: dateKey(date),
              ),
            );
      });

  static void _requireCurrency(String currency) {
    if (!currencyDigits.containsKey(currency)) {
      throw ArgumentError('Choose a supported currency.');
    }
  }

  static String _name(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 120) {
      throw ArgumentError('Enter a name of 1 to 120 characters.');
    }
    return trimmed;
  }
}
