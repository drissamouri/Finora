import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/planning.dart';
import '../../core/recurring_repository.dart';
import '../../core/repository.dart';
import '../accounts/accounts.dart';

class SubscriptionsPage extends ConsumerWidget {
  const SubscriptionsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    final state = ref.watch(recurringProvider);
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    void edit([ScheduledRule? rule]) {
      if (snapshot.accounts.every((item) => item.archived)) {
        showAccountEditor(context, snapshot.currency);
      } else {
        showEditor<bool>(
          context,
          RuleEditor(snapshot: snapshot, rule: rule, subscriptionsOnly: true),
        );
      }
    }

    return state.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const Center(child: Text('Could not load subscriptions.')),
      data: (data) {
        final today = dayOnly(DateTime.now());
        final accounts = {for (final item in snapshot.accounts) item.id: item};
        final subscriptions = data.rules
            .where(
              (rule) =>
                  rule.subscription && accounts.containsKey(rule.accountId),
            )
            .toList();
        final monthly = subscriptions
            .where(
              (rule) =>
                  rule.subscription &&
                  rule.active &&
                  accounts[rule.accountId]?.currency == snapshot.currency &&
                  rule.schedule
                      .between(
                        today,
                        DateTime(today.year + 1, today.month, today.day),
                      )
                      .isNotEmpty,
            )
            .fold(0, (total, rule) {
              final factor = rule.schedule.annualMultiplier;
              return total +
                  roundedRatio(
                    rule.minor,
                    factor.numerator,
                    factor.denominator * 12,
                  );
            });
        return PageBody(
          children: [
            if (subscriptions.isEmpty)
              EmptyPanel(
                icon: Icons.subscriptions_outlined,
                title: 'Track your subscriptions',
                detail:
                    'Choose a payment account, amount, and billing frequency.',
                action: FilledButton.icon(
                  onPressed: edit,
                  icon: const Icon(Icons.add),
                  label: const Text('Add subscription'),
                ),
              )
            else ...[
              GlassPanel(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 12,
                  spacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Active subscriptions',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${formatMinor(monthly, snapshot.currency)} monthly equivalent',
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      onPressed: edit,
                      icon: const Icon(Icons.add),
                      label: const Text('Add subscription'),
                    ),
                  ],
                ),
              ),
              for (final rule in subscriptions)
                GlassPanel(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.subscriptions_outlined),
                        title: Text(rule.title),
                        subtitle: Text(
                          '${rule.schedule.cadence.label} · ${formatMinor(rule.minor, accounts[rule.accountId]!.currency)}${rule.active ? '' : ' · Paused'}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete ${rule.title}',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(context, ref, rule),
                        ),
                        onTap: () => edit(rule),
                      ),
                      if (data.nextManualDue(rule, today) case final date?)
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            onPressed: () async {
                              try {
                                final repository = await ref.read(
                                  recurringRepositoryProvider.future,
                                );
                                await repository.post(rule.id, date);
                              } catch (error) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(userError(error))),
                                  );
                                }
                              }
                            },
                            child: const Text('Record due'),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ScheduledRule rule,
  ) async {
    final confirmed = await confirmAction(
      context,
      'Delete ${rule.title}?',
      'This removes the payment schedule from Finora. '
          'Transactions already recorded will stay in your ledger.',
      'Delete subscription',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final repository = await ref.read(recurringRepositoryProvider.future);
      await repository.deleteSubscription(rule.id);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(userError(error))));
      }
    }
  }
}

class RuleEditor extends ConsumerStatefulWidget {
  const RuleEditor({
    super.key,
    required this.snapshot,
    this.rule,
    this.subscriptionsOnly = false,
  });
  final LedgerSnapshot snapshot;
  final ScheduledRule? rule;
  final bool subscriptionsOnly;

  @override
  ConsumerState<RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends ConsumerState<RuleEditor> {
  late final accounts = widget.snapshot.accounts
      .where((item) => !item.archived)
      .toList();
  late String account =
      accounts.any((item) => item.id == widget.rule?.accountId)
      ? widget.rule!.accountId
      : accounts.first.id;
  late EntryKind kind = widget.rule?.kind ?? EntryKind.expense;
  late Cadence cadence = widget.rule?.schedule.cadence ?? Cadence.monthly;
  late DateTime start = widget.rule?.schedule.start ?? DateTime.now();
  late DateTime? until = widget.rule?.schedule.until;
  late String? category =
      widget.rule?.category ??
      (widget.subscriptionsOnly ? 'Subscriptions' : null);
  late bool subscription =
      widget.subscriptionsOnly || (widget.rule?.subscription ?? false);
  late bool active = widget.rule?.active ?? true;
  late final name = TextEditingController(text: widget.rule?.title);
  late final amount = TextEditingController(
    text: widget.rule == null
        ? ''
        : editMinor(
            widget.rule!.minor,
            widget.snapshot.accounts
                .firstWhere((item) => item.id == widget.rule!.accountId)
                .currency,
          ),
  );
  late final interval = TextEditingController(
    text: '${widget.rule?.schedule.interval ?? 1}',
  );
  String get currency =>
      accounts.firstWhere((item) => item.id == account).currency;

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    interval.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.subscriptionsOnly
        ? widget.rule == null
              ? 'Add subscription'
              : 'Edit subscription'
        : widget.rule == null
        ? 'New recurring payment'
        : 'Edit recurring payment',
    action: widget.subscriptionsOnly ? 'Save subscription' : 'Save rule',
    fields: [
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Name'),
      ),
      if (!widget.subscriptionsOnly)
        ChoiceField(
          label: 'Type',
          value: kind,
          options: {
            EntryKind.income: EntryKind.income.label,
            EntryKind.expense: EntryKind.expense.label,
          },
          onChanged: (value) {
            if (value != null) setState(() => kind = value);
          },
        ),
      ChoiceField(
        label: 'Account',
        value: account,
        options: {for (final item in accounts) item.id: item.name},
        onChanged: (value) {
          if (value != null) setState(() => account = value);
        },
      ),
      AmountField(controller: amount, currency: currency),
      ChoiceField(
        label: 'Category (optional)',
        value: category,
        options: {for (final item in widget.snapshot.categories) item: item},
        onChanged: (value) => setState(() => category = value),
      ),
      ChoiceField(
        label: 'Frequency',
        value: cadence,
        options: {for (final item in Cadence.values) item: item.label},
        onChanged: (value) {
          if (value != null) setState(() => cadence = value);
        },
      ),
      if (cadence == Cadence.custom)
        TextField(
          controller: interval,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Every how many days?'),
        ),
      DateField(
        label: 'Start date',
        value: start,
        onChanged: (value) {
          if (value != null) setState(() => start = value);
        },
      ),
      DateField(
        label: 'End date (optional)',
        optional: true,
        value: until,
        onChanged: (value) => setState(() => until = value),
      ),
      if (!widget.subscriptionsOnly && kind == EntryKind.expense)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Subscription'),
          value: subscription,
          onChanged: (value) => setState(() => subscription = value),
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Active'),
        value: active,
        onChanged: (value) => setState(() => active = value),
      ),
    ],
    onSave: () async {
      final every = cadence == Cadence.custom ? int.tryParse(interval.text) : 1;
      if (every == null || every < 1 || every > 3650) {
        throw const FormatException('Enter an interval from 1 to 3,650 days.');
      }
      final repository = await ref.read(recurringRepositoryProvider.future);
      await repository.save(
        ScheduledRule(
          widget.rule?.id ?? newId.v4(),
          name.text,
          account,
          kind,
          parseMinor(amount.text, currency),
          Schedule(start, cadence, interval: every, until: until),
          category: category,
          subscription: kind == EntryKind.expense && subscription,
          active: widget.rule?.active ?? active,
          autoPost: widget.rule?.autoPost ?? widget.subscriptionsOnly,
        ),
      );
      if (widget.rule != null && widget.rule!.active != active) {
        await repository.setActive(widget.rule!.id, active);
      }
      await repository.postDue(DateTime.now());
    },
  );
}

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});
  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

enum _Window { day, week, month }

class _CalendarPageState extends ConsumerState<CalendarPage> {
  DateTime anchor = dayOnly(DateTime.now());
  _Window window = _Window.month;
  int scrollLimit = 60;

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(ledgerProvider).value;
    final state = ref.watch(recurringProvider).value;
    if (snapshot == null || state == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final first = switch (window) {
      _Window.day => anchor,
      _Window.week => DateTime(
        anchor.year,
        anchor.month,
        anchor.day - anchor.weekday + 1,
      ),
      _Window.month => monthOnly(anchor),
    };
    final last = switch (window) {
      _Window.day => anchor,
      _Window.week => DateTime(first.year, first.month, first.day + 6),
      _Window.month => DateTime(first.year, first.month + 1, 0),
    };
    final accounts = {for (final item in snapshot.accounts) item.id: item};
    final events = [
      for (final rule in state.rules.where((item) => item.active))
        for (final date in rule.schedule.between(first, last))
          (date: date, rule: rule),
    ]..sort((a, b) => a.date.compareTo(b.date));
    final goals = snapshot.goals.where(
      (goal) =>
          goal.due != null &&
          !goal.due!.isBefore(first) &&
          !goal.due!.isAfter(last),
    );

    void move(int direction) => setState(() {
      if (window == _Window.month) {
        final target = DateTime(anchor.year, anchor.month + direction);
        anchor = DateTime(
          target.year,
          target.month,
          math.min(anchor.day, DateTime(target.year, target.month + 1, 0).day),
        );
      } else {
        anchor = DateTime(
          anchor.year,
          anchor.month,
          anchor.day + direction * (window == _Window.day ? 1 : 7),
        );
      }
      scrollLimit = 60;
    });

    return PageBody(
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<_Window>(
                segments: const [
                  ButtonSegment(value: _Window.day, label: Text('Day')),
                  ButtonSegment(value: _Window.week, label: Text('Week')),
                  ButtonSegment(value: _Window.month, label: Text('Month')),
                ],
                selected: {window},
                onSelectionChanged: (value) => setState(() {
                  window = value.single;
                  scrollLimit = 60;
                }),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous period',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => move(-1),
                  ),
                  Expanded(
                    child: Text(
                      window == _Window.month
                          ? DateFormat.yMMMM().format(first)
                          : '${DateFormat.MMMd().format(first)}${first == last ? '' : ' – ${DateFormat.MMMd().format(last)}'}',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next period',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => move(1),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (events.isEmpty && goals.isEmpty)
          const EmptyPanel(
            icon: Icons.event_available_outlined,
            title: 'Nothing scheduled',
            detail: 'Recurring payments and savings target dates appear here.',
          ),
        if (events.isNotEmpty || goals.isNotEmpty)
          GlassPanel(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                for (final event in events.take(scrollLimit))
                  Builder(
                    builder: (context) {
                      final posted = state.isPosted(event.rule, event.date);
                      final account = accounts[event.rule.accountId]!;
                      final due = !event.date.isAfter(dayOnly(DateTime.now()));
                      return ListTile(
                        title: Text(event.rule.title),
                        leading: Icon(
                          event.rule.kind == EntryKind.income
                              ? Icons.south_west
                              : Icons.event_repeat,
                        ),
                        subtitle: Text(
                          '${DateFormat.MMMd().format(event.date)} · ${formatMinor(event.rule.minor, account.currency)}',
                        ),
                        trailing: posted
                            ? const Tooltip(
                                message: 'Already recorded',
                                child: Icon(Icons.check_circle_outline),
                              )
                            : due && !account.archived
                            ? TextButton(
                                onPressed: () async {
                                  if (!await confirmAction(
                                    context,
                                    'Record this occurrence?',
                                    'It will be added to your transactions.',
                                    'Record',
                                  )) {
                                    return;
                                  }
                                  if (!context.mounted) return;
                                  try {
                                    final repository = await ref.read(
                                      recurringRepositoryProvider.future,
                                    );
                                    await repository.post(
                                      event.rule.id,
                                      event.date,
                                    );
                                  } catch (error) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(
                                              content: Text(userError(error)),
                                            ),
                                          );
                                    }
                                  }
                                },
                                child: const Text('Record'),
                              )
                            : null,
                      );
                    },
                  ),
                if (events.length > scrollLimit)
                  TextButton(
                    onPressed: () => setState(() => scrollLimit += 60),
                    child: const Text('Show more'),
                  ),
                for (final goal in goals)
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(goal.name),
                    subtitle: Text(
                      'Savings target · ${DateFormat.MMMd().format(goal.due!)}',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
