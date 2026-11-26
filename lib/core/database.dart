import 'package:drift/drift.dart';

part 'database.g.dart';

@DataClassName('AccountRow')
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get kind => text()();
  IntColumn get opening => integer()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get name => text()();
  @override
  Set<Column<Object>> get primaryKey => {name};
}

@DataClassName('EntryRow')
@TableIndex(name: 'entries_account_date', columns: {#accountId, #postedOn})
@TableIndex(name: 'entries_date', columns: {#postedOn})
class Entries extends Table {
  TextColumn get id => text()();
  @ReferenceName('sourceEntries')
  TextColumn get accountId => text().references(Accounts, #id)();
  @ReferenceName('receivedEntries')
  TextColumn get destinationId => text().nullable().references(Accounts, #id)();
  TextColumn get kind => text()();
  TextColumn get category => text().nullable().references(Categories, #name)();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get postedOn => text()();
  IntColumn get minor => integer()();
  IntColumn get destinationMinor => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get modifiedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SplitRow')
class EntrySplits extends Table {
  TextColumn get entryId =>
      text().references(Entries, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get category => text().references(Categories, #name)();
  IntColumn get minor => integer()();
  @override
  Set<Column<Object>> get primaryKey => {entryId, position};
}

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get currency => text()();
  TextColumn get category => text().references(Categories, #name)();
  TextColumn get month => text()();
  IntColumn get limit => integer()();
  @override
  Set<Column<Object>> get primaryKey => {currency, category, month};
}

@DataClassName('GoalRow')
class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get currency => text()();
  IntColumn get target => integer()();
  TextColumn get due => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ContributionRow')
@TableIndex(name: 'contributions_goal_date', columns: {#goalId, #postedOn})
class GoalContributions extends Table {
  TextColumn get id => text()();
  TextColumn get goalId =>
      text().references(Goals, #id, onDelete: KeyAction.cascade)();
  IntColumn get minor => integer()();
  TextColumn get postedOn => text()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('PreferenceRow')
class Preferences extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DataClassName('AuditRow')
class AuditEntries extends Table {
  TextColumn get id => text()();
  TextColumn get entityId => text()();
  TextColumn get action => text()();
  TextColumn get detail => text()();
  DateTimeColumn get recordedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('RecurringRuleRow')
class RecurringRules extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get accountId => text().references(Accounts, #id)();
  TextColumn get category => text().nullable().references(Categories, #name)();
  IntColumn get minor => integer()();
  TextColumn get kind => text()();
  TextColumn get startOn => text()();
  TextColumn get untilOn => text().nullable()();
  TextColumn get cadence => text()();
  IntColumn get interval => integer()();
  BoolColumn get subscription => boolean()();
  BoolColumn get active => boolean()();
  @ReferenceName('incomingSchedules')
  TextColumn get destinationId => text().nullable().references(Accounts, #id)();
  IntColumn get destinationMinor => integer().nullable()();
  TextColumn get details => text().nullable()();
  BoolColumn get autoPost => boolean().nullable()();
  TextColumn get goalId => text().nullable().references(Goals, #id)();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('OccurrenceRow')
class RecurringOccurrences extends Table {
  TextColumn get ruleId =>
      text().references(RecurringRules, #id, onDelete: KeyAction.cascade)();
  TextColumn get postedOn => text()();
  TextColumn get entryId =>
      text().nullable().references(Entries, #id, onDelete: KeyAction.setNull)();
  @override
  Set<Column<Object>> get primaryKey => {ruleId, postedOn};
}

@DataClassName('HoldingRow')
class Holdings extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  TextColumn get currency => text()();
  TextColumn get quantity => text()();
  IntColumn get cost => integer()();
  IntColumn get fees => integer()();
  TextColumn get purchasedOn => text()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ValuationRow')
class Valuations extends Table {
  TextColumn get holdingId =>
      text().references(Holdings, #id, onDelete: KeyAction.cascade)();
  TextColumn get assessedOn => text()();
  IntColumn get minor => integer()();
  @override
  Set<Column<Object>> get primaryKey => {holdingId, assessedOn};
}

@DataClassName('ExchangeRateRow')
class ExchangeRatesTable extends Table {
  TextColumn get id => text()();
  TextColumn get base => text().withLength(min: 3, max: 3)();
  TextColumn get quote => text().withLength(min: 3, max: 3)();
  TextColumn get effectiveOn => text()();
  TextColumn get rate => text()();
  @override
  String get tableName => 'exchange_rates';
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Accounts,
    Categories,
    Entries,
    EntrySplits,
    Budgets,
    Goals,
    GoalContributions,
    Preferences,
    AuditEntries,
    RecurringRules,
    RecurringOccurrences,
    Holdings,
    Valuations,
    ExchangeRatesTable,
  ],
)
class LedgerDatabase extends _$LedgerDatabase {
  LedgerDatabase(super.executor);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.createTable(recurringRules);
        await migrator.createTable(recurringOccurrences);
      }
      if (from < 3) {
        await migrator.createTable(holdings);
        await migrator.createTable(valuations);
      }
      if (from < 4) {
        await migrator.addColumn(entries, entries.destinationMinor);
        await migrator.createTable(exchangeRatesTable);
      }
      if (from >= 2 && from < 5) {
        await migrator.addColumn(recurringRules, recurringRules.destinationId);
        await migrator.addColumn(
          recurringRules,
          recurringRules.destinationMinor,
        );
        await migrator.addColumn(recurringRules, recurringRules.details);
        await migrator.addColumn(recurringRules, recurringRules.autoPost);
        await migrator.addColumn(recurringRules, recurringRules.goalId);
      }
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA busy_timeout = 5000');
    },
  );
}
