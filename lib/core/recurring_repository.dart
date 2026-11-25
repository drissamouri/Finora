import 'package:drift/drift.dart';

import 'database.dart';
import 'ledger.dart';
import 'money.dart';
import 'planning.dart';
import 'repository.dart';

class ScheduledRule {
  const ScheduledRule(
    this.id,
    this.title,
    this.accountId,
    this.kind,
    this.minor,
    this.schedule, {
    this.category,
    this.subscription = false,
    this.active = true,
  });
  final String id, title, accountId;
  final String? category;
  final EntryKind kind;
  final int minor;
  final Schedule schedule;
  final bool subscription, active;

  factory ScheduledRule.fromRow(RecurringRuleRow row) => ScheduledRule(
    row.id,
    row.title,
    row.accountId,
    EntryKind.values.byName(row.kind),
    row.minor,
    Schedule(
      DateTime.parse(row.startOn),
      Cadence.values.byName(row.cadence),
      interval: row.interval,
      until: row.untilOn == null ? null : DateTime.parse(row.untilOn!),
    ),
    category: row.category,
    subscription: row.subscription,
    active: row.active,
  );

  RecurringRuleRow toRow() => RecurringRuleRow(
    id: id,
    title: title.trim(),
    accountId: accountId,
    category: category,
    minor: minor,
    kind: kind.name,
    startOn: dateKey(schedule.start),
    untilOn: schedule.until == null ? null : dateKey(schedule.until!),
    cadence: schedule.cadence.name,
    interval: schedule.interval,
    subscription: subscription,
    active: active,
  );
}

class RecurringState {
  const RecurringState(this.rules, this.posted);
  final List<ScheduledRule> rules;
  final Set<(String, String)> posted;
  bool isPosted(ScheduledRule rule, DateTime date) =>
      posted.contains((rule.id, dateKey(date)));
}

class RecurringRepository {
  RecurringRepository(this.ledger);
  final LedgerRepository ledger;
  LedgerDatabase get _db => ledger.db;

  Stream<RecurringState> watch() => _db
      .customSelect(
        'SELECT 1 AS recurrence_refresh',
        readsFrom: {_db.recurringRules, _db.recurringOccurrences},
      )
      .watch()
      .asyncMap(
        (_) => _db.transaction(() async {
          final rules = await (_db.select(
            _db.recurringRules,
          )..orderBy([(row) => OrderingTerm.asc(row.title)])).get();
          final posted = await _db.select(_db.recurringOccurrences).get();
          return RecurringState(rules.map(ScheduledRule.fromRow).toList(), {
            for (final row in posted) (row.ruleId, row.postedOn),
          });
        }),
      );

  Future<void> save(ScheduledRule rule) => _db.transaction(() async {
    if (rule.title.trim().isEmpty || rule.title.trim().length > 120) {
      throw ArgumentError('Enter a name of 1 to 120 characters.');
    }
    if (rule.minor <= 0 || rule.minor > maxMinor) {
      throw ArgumentError('Enter a positive amount.');
    }
    if (rule.kind != EntryKind.expense && rule.kind != EntryKind.income ||
        rule.subscription && rule.kind != EntryKind.expense) {
      throw ArgumentError('A subscription must be an expense.');
    }
    final account = await (_db.select(
      _db.accounts,
    )..where((row) => row.id.equals(rule.accountId))).getSingleOrNull();
    if (account == null || account.archived) {
      throw ArgumentError('Choose an active account.');
    }
    if (rule.category != null) {
      await _db
          .into(_db.categories)
          .insert(
            CategoryRow(name: rule.category!),
            mode: InsertMode.insertOrIgnore,
          );
    }
    await _db.into(_db.recurringRules).insertOnConflictUpdate(rule.toRow());
  });

  Future<void> setActive(String id, bool active) async {
    await (_db.update(_db.recurringRules)..where((row) => row.id.equals(id)))
        .write(RecurringRulesCompanion(active: Value(active)));
  }

  Future<bool> post(String id, DateTime date) => _db.transaction(() async {
    final dateText = dateKey(date);
    final occurrence =
        await (_db.select(_db.recurringOccurrences)..where(
              (row) => row.ruleId.equals(id) & row.postedOn.equals(dateText),
            ))
            .getSingleOrNull();
    if (occurrence != null) return false;
    final row = await (_db.select(
      _db.recurringRules,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    if (row == null || !row.active) {
      throw ArgumentError('This rule is paused or unavailable.');
    }
    final rule = ScheduledRule.fromRow(row);
    if (rule.schedule.between(date, date).isEmpty ||
        dayOnly(date).isAfter(dayOnly(DateTime.now()))) {
      throw ArgumentError(
        'Only scheduled occurrences due today or earlier can be recorded.',
      );
    }
    final entry = Entry(
      id: newId.v4(),
      accountId: rule.accountId,
      kind: rule.kind,
      minor: rule.minor,
      date: date,
      title: rule.title,
      category: rule.category,
    );
    await ledger.saveEntry(entry);
    await _db
        .into(_db.recurringOccurrences)
        .insert(
          OccurrenceRow(ruleId: id, postedOn: dateText, entryId: entry.id),
        );
    return true;
  });
}
