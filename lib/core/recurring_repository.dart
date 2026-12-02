import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import 'database.dart';
import 'finora_data.dart';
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
    this.autoPost = false,
    this.destinationId,
    this.destinationMinor,
    this.notes = '',
    this.splits = const [],
    this.goalId,
  });
  final String id, title, accountId, notes;
  final String? category, destinationId, goalId;
  final EntryKind kind;
  final int minor;
  final int? destinationMinor;
  final List<Split> splits;
  final Schedule schedule;
  final bool subscription, active, autoPost;

  factory ScheduledRule.fromRow(RecurringRuleRow row) {
    final details = row.details == null
        ? const <String, dynamic>{}
        : jsonDecode(row.details!) as Map<String, dynamic>;
    return ScheduledRule(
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
      autoPost: row.autoPost == true,
      destinationId: row.destinationId,
      destinationMinor: row.destinationMinor,
      goalId: row.goalId,
      notes: details['notes'] as String? ?? '',
      splits: [
        for (final split in details['splits'] as List<dynamic>? ?? const [])
          Split(split['category'] as String, split['minor'] as int),
      ],
    );
  }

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
    autoPost: autoPost,
    destinationId: destinationId,
    destinationMinor: destinationMinor,
    goalId: goalId,
    details: notes.isEmpty && splits.isEmpty
        ? null
        : jsonEncode({
            'notes': notes,
            'splits': [
              for (final split in splits)
                {'category': split.category, 'minor': split.minor},
            ],
          }),
  );
}

class RecurringState {
  const RecurringState(this.rules, this.posted);
  final List<ScheduledRule> rules;
  final Set<(String, String)> posted;
  bool isPosted(ScheduledRule rule, DateTime date) =>
      posted.contains((rule.id, dateKey(date)));

  DateTime? nextManualDue(ScheduledRule rule, DateTime through) =>
      rule.active && !rule.autoPost
      ? rule.schedule
            .between(rule.schedule.start, through)
            .where((date) => !isPosted(rule, date))
            .firstOrNull
      : null;

  Iterable<DateTime> upcomingGoalContributions(
    ScheduledRule rule,
    DateTime from,
  ) {
    final today = dayOnly(from);
    final start = today.isBefore(rule.schedule.start)
        ? rule.schedule.start
        : today;
    return rule.schedule
        .between(start, DateTime(start.year + 50, start.month, start.day))
        .where((date) => !isPosted(rule, date));
  }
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
    if (!validScheduledKind(rule.kind, rule.subscription) ||
        (rule.kind.requiresDestination != (rule.destinationId != null))) {
      throw ArgumentError('Choose a valid scheduled transaction.');
    }
    final account = await (_db.select(
      _db.accounts,
    )..where((row) => row.id.equals(rule.accountId))).getSingleOrNull();
    if (account == null || account.archived) {
      throw ArgumentError('Choose an active account.');
    }
    final destinationId = rule.destinationId;
    final destination = destinationId == null
        ? null
        : await (_db.select(
            _db.accounts,
          )..where((row) => row.id.equals(destinationId))).getSingleOrNull();
    if ((destinationId != null &&
            (destination == null ||
                destination.archived ||
                destination.id == account.id)) ||
        !validDestinationMinor(
          rule.kind,
          account.currency,
          destination?.currency,
          rule.destinationMinor,
        ) ||
        !validScheduledSplits(rule)) {
      throw ArgumentError(
        'Check the destination, received amount, and category splits.',
      );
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

  Future<void> saveMonthly(Entry template) => _db.transaction(() async {
    final rule = ScheduledRule(
      newId.v4(),
      template.title,
      template.accountId,
      template.kind,
      template.minor,
      Schedule(template.date, Cadence.monthly),
      category: template.category,
      autoPost: true,
      destinationId: template.destinationId,
      destinationMinor: template.destinationMinor,
      notes: template.notes,
      splits: template.splits,
    );
    await save(rule);
    if (!dayOnly(template.date).isAfter(dayOnly(DateTime.now()))) {
      await ledger.saveEntry(template);
      await _writeOccurrence(rule.id, template.date, template.id);
      await postDue(DateTime.now());
    }
  });

  Future<String> saveFundedGoal({
    required String name,
    required String sourceId,
    required int target,
    required int monthly,
    required DateTime start,
    DateTime? due,
  }) => _db.transaction(() async {
    final source = await _goalFundingSource(sourceId);
    _validateMonthlyContribution(monthly);
    final goalId = await ledger.addGoal(name, source.currency, target, due);
    final savings = await ledger.addAccount(
      name,
      source.currency,
      AccountKind.savings,
      0,
      notes: 'Goal savings',
    );
    await save(
      ScheduledRule(
        newId.v4(),
        name,
        source.id,
        EntryKind.transfer,
        monthly,
        Schedule(start, Cadence.monthly),
        autoPost: true,
        destinationId: savings,
        goalId: goalId,
      ),
    );
    if (!dayOnly(start).isAfter(dayOnly(DateTime.now()))) {
      await postDue(DateTime.now());
    }
    return goalId;
  });

  Future<void> updateFundedGoal({
    required String id,
    required String name,
    required int target,
    required int monthly,
    required String sourceId,
    DateTime? due,
    DateTime? firstContribution,
  }) => _db.transaction(() async {
    final current = await (_db.select(
      _db.recurringRules,
    )..where((row) => row.goalId.equals(id))).getSingleOrNull();
    if (current == null) {
      throw ArgumentError('This goal no longer has scheduled funding.');
    }
    _validateMonthlyContribution(monthly);
    if (sourceId != current.accountId) {
      if (sourceId == current.destinationId) {
        throw ArgumentError('Choose a different account to fund this goal.');
      }
      final source = await _goalFundingSource(sourceId);
      final goal = await (_db.select(
        _db.goals,
      )..where((row) => row.id.equals(id))).getSingle();
      if (source.currency != goal.currency) {
        throw ArgumentError('Choose a source in ${goal.currency}.');
      }
    }
    final today = dayOnly(DateTime.now());
    final start =
        firstContribution == null ||
            dateKey(firstContribution) == current.startOn
        ? null
        : dayOnly(firstContribution);
    await ledger.updateGoal(id, name, target, due);
    final changesFunding =
        start != null ||
        monthly != current.minor ||
        sourceId != current.accountId;
    if (start != null) {
      await _retainFundedGoalMonths(ScheduledRule.fromRow(current), start);
    } else if (changesFunding) {
      final rule = ScheduledRule.fromRow(current);
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      for (final date in rule.schedule.between(
        rule.schedule.start,
        yesterday,
      )) {
        await _writeOccurrence(rule.id, date, null, ignoreExisting: true);
      }
    }
    await (_db.update(
      _db.recurringRules,
    )..where((row) => row.id.equals(current.id))).write(
      RecurringRulesCompanion(
        title: Value(name.trim()),
        accountId: Value(sourceId),
        minor: Value(monthly),
        startOn: start == null ? const Value.absent() : Value(dateKey(start)),
      ),
    );
    if (changesFunding && current.active) await postDue(today);
  });

  Future<void> _retainFundedGoalMonths(
    ScheduledRule rule,
    DateTime start,
  ) async {
    final recorded =
        await (_db.select(_db.recurringOccurrences)..where(
              (row) => row.ruleId.equals(rule.id) & row.entryId.isNotNull(),
            ))
            .get();
    final schedule = Schedule(
      start,
      rule.schedule.cadence,
      interval: rule.schedule.interval,
      until: rule.schedule.until,
    );
    final fundedMonths = {
      for (final occurrence in recorded)
        monthOnly(DateTime.parse(occurrence.postedOn)),
    };
    // Changing the scheduled day still leaves already funded months complete.
    for (final month in fundedMonths) {
      final end = DateTime(month.year, month.month + 1, 0);
      for (final date in schedule.between(month, end)) {
        await _writeOccurrence(rule.id, date, null, ignoreExisting: true);
      }
    }
  }

  Future<AccountRow> _goalFundingSource(String id) async {
    final source = await (_db.select(
      _db.accounts,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    final goalReserve =
        await (_db.select(_db.recurringRules)
              ..where(
                (row) => row.destinationId.equals(id) & row.goalId.isNotNull(),
              )
              ..limit(1))
            .getSingleOrNull();
    if (source == null ||
        source.archived ||
        goalReserve != null ||
        !AccountKind.values.byName(source.kind).isCash) {
      throw ArgumentError('Choose an active cash or savings account.');
    }
    return source;
  }

  Future<void> withdrawFromGoal(String goalId, String accountId, int amount) =>
      _db.transaction(() async {
        final snapshot = await ledger.read();
        final goal = snapshot.goals
            .where((item) => item.id == goalId)
            .firstOrNull;
        final reserve = snapshot.accounts
            .where((account) => account.id == goal?.savingsAccountId)
            .firstOrNull;
        final destination = await _goalFundingSource(accountId);
        if (goal == null || reserve == null || reserve.archived) {
          throw ArgumentError('This goal is unavailable.');
        }
        if (destination.currency != goal.currency) {
          throw ArgumentError('Choose an account in ${goal.currency}.');
        }
        if (amount <= 0 || !validMinor(amount) || amount > goal.allocated) {
          throw ArgumentError('Enter an amount within the funded balance.');
        }
        await ledger.saveEntry(
          Entry(
            id: newId.v4(),
            accountId: reserve.id,
            destinationId: destination.id,
            kind: EntryKind.transfer,
            minor: amount,
            date: DateTime.now(),
            title: goal.name,
          ),
        );
      });

  void _validateMonthlyContribution(int monthly) {
    if (monthly <= 0 || !validMinor(monthly)) {
      throw ArgumentError('Enter a positive monthly contribution.');
    }
  }

  Future<void> setActive(String id, bool active) => _db.transaction(() async {
    final current = await (_db.select(
      _db.recurringRules,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    if (current != null &&
        !current.active &&
        active &&
        current.autoPost == true) {
      final rule = ScheduledRule.fromRow(current);
      final now = DateTime.now();
      for (final date in rule.schedule.between(
        rule.schedule.start,
        DateTime(now.year, now.month, now.day - 1),
      )) {
        await _writeOccurrence(id, date, null, ignoreExisting: true);
      }
    }
    await (_db.update(_db.recurringRules)..where((row) => row.id.equals(id)))
        .write(RecurringRulesCompanion(active: Value(active)));
  });

  Future<void> deleteSubscription(String id) async {
    await (_db.delete(
      _db.recurringRules,
    )..where((row) => row.id.equals(id) & row.subscription)).go();
  }

  Future<void> postDue(DateTime through) => _db.transaction(() async {
    final enabled = (await _db.select(_db.accounts).get())
        .where((account) => !account.archived)
        .map((account) => account.id)
        .toSet();
    final completed = {
      for (final row in await _db.select(_db.recurringOccurrences).get())
        (row.ruleId, row.postedOn),
    };
    final rules = await (_db.select(
      _db.recurringRules,
    )..where((row) => row.active & row.autoPost.equals(true))).get();
    final due = <(ScheduledRule, DateTime)>[];
    for (final row in rules) {
      if (!enabled.contains(row.accountId) ||
          (row.destinationId != null && !enabled.contains(row.destinationId))) {
        continue;
      }
      final rule = ScheduledRule.fromRow(row);
      for (final date in rule.schedule.between(rule.schedule.start, through)) {
        if (!completed.contains((rule.id, dateKey(date)))) {
          due.add((rule, date));
        }
      }
    }
    due.sort(compareScheduledOccurrences);
    for (final (rule, date) in due) {
      await post(rule.id, date);
    }
  });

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
    var minor = rule.minor;
    final goalId = rule.goalId;
    if (goalId != null) {
      final snapshot = await ledger.read();
      final goal = snapshot.goals.firstWhere((goal) => goal.id == goalId);
      minor = math.min(minor, goal.remaining);
      if (minor <= 0) {
        await _writeOccurrence(id, date, null);
        return false;
      }
      final source = snapshot.accounts.firstWhere(
        (account) => account.id == rule.accountId,
      );
      final today = accountBalances([source], snapshot.entries, DateTime.now());
      final historical = accountBalances([source], snapshot.entries, date);
      final required = BigInt.from(minor);
      if (today[source.id]! < required || historical[source.id]! < required) {
        await _writeOccurrence(id, date, null);
        return false;
      }
    }
    final entry = Entry(
      id: newId.v4(),
      accountId: rule.accountId,
      kind: rule.kind,
      minor: minor,
      date: date,
      title: rule.title,
      category: rule.category,
      destinationId: rule.destinationId,
      destinationMinor: rule.destinationMinor,
      notes: rule.notes,
      splits: rule.splits,
    );
    await ledger.saveEntry(entry);
    if (goalId != null) await ledger.contribute(goalId, minor, date);
    await _writeOccurrence(id, date, entry.id);
    return true;
  });

  Future<void> _writeOccurrence(
    String id,
    DateTime date,
    String? entryId, {
    bool ignoreExisting = false,
  }) async {
    await _db
        .into(_db.recurringOccurrences)
        .insert(
          OccurrenceRow(ruleId: id, postedOn: dateKey(date), entryId: entryId),
          mode: ignoreExisting ? InsertMode.insertOrIgnore : InsertMode.insert,
        );
  }
}

bool validScheduledKind(EntryKind kind, bool subscription) => subscription
    ? kind == EntryKind.expense
    : kind == EntryKind.income ||
          kind == EntryKind.expense ||
          kind == EntryKind.transfer;

bool validScheduledSplits(ScheduledRule rule) =>
    rule.splits.isEmpty ||
    (rule.kind == EntryKind.expense &&
        rule.category == null &&
        rule.splits.every(
          (split) =>
              split.minor > 0 &&
              validMinor(split.minor) &&
              split.category.trim().isNotEmpty &&
              split.category.trim().length <= 120 &&
              split.category.trim() != overallCategory,
        ) &&
        rule.splits.fold(
              BigInt.zero,
              (total, split) => total + BigInt.from(split.minor),
            ) ==
            BigInt.from(rule.minor));

int compareScheduledOccurrences(
  (ScheduledRule, DateTime) a,
  (ScheduledRule, DateTime) b,
) {
  final date = a.$2.compareTo(b.$2);
  if (date != 0) return date;
  int priority(ScheduledRule rule) => rule.kind == EntryKind.income
      ? 0
      : rule.goalId == null
      ? 1
      : 2;
  final order = priority(a.$1).compareTo(priority(b.$1));
  return order == 0 ? a.$1.id.compareTo(b.$1.id) : order;
}
