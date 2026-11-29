import 'package:material_ui/material_ui.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/recurring_repository.dart';
import '../../core/repository.dart';
import '../accounts/accounts.dart';

class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key});
  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  String query = '';
  EntryKind? kind;
  String? account, category;
  DateTimeRange? range;
  bool newest = true;
  int limit = 60;

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final names = {for (final item in snapshot.accounts) item.id: item.name};
    final result = snapshot.entries.where((entry) {
      final match =
          '${entry.title} ${entry.notes} ${entry.category ?? ''} ${names[entry.accountId] ?? ''}'
              .toLowerCase()
              .contains(query);
      return match &&
          (kind == null || entry.kind == kind) &&
          (account == null ||
              entry.accountId == account ||
              entry.destinationId == account) &&
          (category == null ||
              entry.category == category ||
              entry.splits.any((split) => split.category == category)) &&
          (range == null ||
              (!entry.date.isBefore(range!.start) &&
                  !entry.date.isAfter(range!.end)));
    }).toList();
    final rows = (newest ? result : result.reversed).take(limit).toList();
    void add() => showEntryEditor(context, ref, snapshot);
    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            onPressed: () =>
                showEditor<void>(context, const TransactionSchedules()),
            icon: const Icon(Icons.event_repeat),
            label: const Text('Scheduled transactions'),
          ),
        ),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Search transactions',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) => setState(() {
                  query = value.trim().toLowerCase();
                  limit = 60;
                }),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: 155,
                    child: ChoiceField<EntryKind>(
                      label: 'Type',
                      value: kind,
                      options: {
                        for (final item in EntryKind.values) item: item.label,
                      },
                      onChanged: (value) => setState(() => kind = value),
                    ),
                  ),
                  SizedBox(
                    width: 155,
                    child: ChoiceField<String>(
                      label: 'Account',
                      value: account,
                      options: names,
                      onChanged: (value) => setState(() => account = value),
                    ),
                  ),
                  SizedBox(
                    width: 155,
                    child: ChoiceField<String>(
                      label: 'Category',
                      value: category,
                      options: {
                        for (final item in snapshot.categories) item: item,
                      },
                      onChanged: (value) => setState(() => category = value),
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(
                      range == null
                          ? 'Date range'
                          : '${DateFormat.MMMd().format(range!.start)} – ${DateFormat.MMMd().format(range!.end)}',
                    ),
                    onPressed: () async {
                      final value = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(1900),
                        lastDate: DateTime.now(),
                        initialDateRange: range,
                      );
                      if (mounted && value != null) {
                        setState(() => range = value);
                      }
                    },
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => newest = !newest),
                    icon: const Icon(Icons.sort),
                    label: Text(newest ? 'Newest first' : 'Oldest first'),
                  ),
                  if (kind != null ||
                      account != null ||
                      category != null ||
                      range != null)
                    TextButton(
                      onPressed: () => setState(() {
                        kind = null;
                        account = null;
                        category = null;
                        range = null;
                      }),
                      child: const Text('Clear filters'),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (rows.isEmpty)
          EmptyPanel(
            icon: Icons.receipt_long_outlined,
            title: snapshot.entries.isEmpty
                ? 'Your activity starts here'
                : 'No matching transactions',
            detail: snapshot.entries.isEmpty
                ? 'Record income, an expense, or a transfer to get started.'
                : 'Try another search or clear the filters.',
            action: snapshot.entries.isEmpty
                ? FilledButton(
                    onPressed: add,
                    child: const Text('Add transaction'),
                  )
                : null,
          )
        else
          GlassPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i == 0 ||
                      dateKey(rows[i - 1].date) != dateKey(rows[i].date))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 0, 2),
                        child: Text(
                          DateFormat.yMMMd().format(rows[i].date),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ),
                  EntryTile(entry: rows[i], snapshot: snapshot),
                ],
                if (result.length > limit)
                  TextButton(
                    onPressed: () => setState(() => limit += 60),
                    child: const Text('Show more'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class TransactionSchedules extends ConsumerWidget {
  const TransactionSchedules({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(recurringProvider);
    final accounts =
        ref.watch(ledgerProvider).value?.accounts ?? const <LedgerAccount>[];
    final now = DateTime.now();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Scheduled transactions',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                tooltip: 'Close',
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          state.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) =>
                const Text('Could not load scheduled transactions.'),
            data: (data) {
              final rules = data.rules
                  .where((rule) => !rule.subscription && rule.goalId == null)
                  .toList();
              if (rules.isEmpty) {
                return const Text(
                  'Turn on Repeat monthly when you add a transaction.',
                );
              }
              return Column(
                children: [
                  for (final rule in rules)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(rule.title),
                      subtitle: Text(
                        [
                          rule.kind.label,
                          rule.schedule.cadence.label,
                          if (accounts
                                  .where(
                                    (account) => account.id == rule.accountId,
                                  )
                                  .firstOrNull
                              case final account?)
                            formatMinor(rule.minor, account.currency),
                          if (!rule.active) 'Paused',
                        ].join(' · '),
                      ),
                      trailing: switch (data.nextManualDue(rule, now)) {
                        final date? => TextButton(
                          onPressed: () async {
                            try {
                              final schedules = await ref.read(
                                recurringRepositoryProvider.future,
                              );
                              await schedules.post(rule.id, date);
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
                        null => TextButton(
                          onPressed: () async {
                            final schedules = await ref.read(
                              recurringRepositoryProvider.future,
                            );
                            await schedules.setActive(rule.id, !rule.active);
                            if (!rule.active) await schedules.postDue(now);
                          },
                          child: Text(rule.active ? 'Pause' : 'Resume'),
                        ),
                      },
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

IconData entryIcon(EntryKind kind) => switch (kind) {
  EntryKind.income => Icons.south_west,
  EntryKind.refund => Icons.replay,
  EntryKind.expense || EntryKind.interest => Icons.north_east,
  EntryKind.adjustment => Icons.balance,
  _ => Icons.swap_horiz,
};
Color entryColor(BuildContext context, EntryKind kind) => switch (kind) {
  EntryKind.income || EntryKind.refund => positive(context),
  EntryKind.expense || EntryKind.interest => negative(context),
  _ => Theme.of(context).colorScheme.primary,
};

String entryAmount(Entry entry, String currency) {
  final direction = switch (entry.kind) {
    EntryKind.income || EntryKind.refund => '+',
    EntryKind.expense || EntryKind.interest => '−',
    _ => '',
  };
  return '$direction${formatMinor(entry.minor, currency)}';
}

class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.snapshot,
    this.subtitle,
  });
  final Entry entry;
  final LedgerSnapshot snapshot;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final account = snapshot.accounts
        .where((item) => item.id == entry.accountId)
        .first;
    final color = entryColor(context, entry.kind);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: .13),
        foregroundColor: color,
        child: Icon(entryIcon(entry.kind), size: 19),
      ),
      title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        subtitle ?? '${entry.category ?? entry.kind.label} · ${account.name}',
        maxLines: subtitle == null ? 1 : 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        entryAmount(entry, account.currency),
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
      onTap: () => showTransactionDetails(context, snapshot, entry),
    );
  }
}

void showEntryEditor(
  BuildContext context,
  WidgetRef ref,
  LedgerSnapshot snapshot, {
  Entry? entry,
  bool duplicate = false,
  EntryKind initialKind = EntryKind.expense,
  String? initialAccount,
}) {
  final minimumAccounts = initialKind == EntryKind.transfer ? 2 : 1;
  if (entry == null &&
      snapshot.accounts.where((account) => !account.archived).length <
          minimumAccounts) {
    showAccountEditor(context, snapshot.currency);
    return;
  }
  showEditor<bool>(
    context,
    EntryEditor(
      snapshot: snapshot,
      entry: entry,
      duplicate: duplicate,
      initialKind: initialKind,
      initialAccount: initialAccount,
    ),
  );
}

void showTransactionDetails(
  BuildContext parent,
  LedgerSnapshot snapshot,
  Entry entry,
) {
  final source = snapshot.accounts.firstWhere(
    (account) => account.id == entry.accountId,
  );
  final destination = snapshot.accounts
      .where((account) => account.id == entry.destinationId)
      .firstOrNull;
  showEditor<void>(
    parent,
    Consumer(
      builder: (context, ref, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              entryAmount(entry, source.currency),
              style: Theme.of(context).textTheme.headlineLarge
                  ?.copyWith(color: entryColor(context, entry.kind)),
            ),
            const SizedBox(height: 6),
            Text(
              '${DateFormat.yMMMd().format(entry.date)} · ${entry.kind.label}',
            ),
            Text(
              destination == null
                  ? source.name
                  : '${source.name} → ${destination.name}',
            ),
            if (destination != null && entry.destinationMinor != null)
              Text(
                'Received ${formatMinor(entry.destinationMinor!, destination.currency)}',
              ),
            if (entry.category != null) Text(entry.category!),
            if (entry.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(entry.notes),
              ),
            for (final split in entry.splits)
              Text(
                '${split.category} · ${formatMinor(split.minor, source.currency)}',
              ),
            const SizedBox(height: 16),
            if (entry.goalFunding)
              const Text('Monthly goal contribution')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () {
                      Navigator.pop(context);
                      showEntryEditor(parent, ref, snapshot, entry: entry);
                    },
                    child: const Text('Edit'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      showEntryEditor(
                        parent,
                        ref,
                        snapshot,
                        entry: entry,
                        duplicate: true,
                      );
                    },
                    child: const Text('Duplicate'),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (!await confirmAction(
                        context,
                        'Delete transaction?',
                        'Balances and reports will be recalculated.',
                        'Delete',
                      )) {
                        return;
                      }
                      if (!context.mounted) return;
                      try {
                        final repository = await ref.read(
                          repositoryProvider.future,
                        );
                        await repository.deleteEntry(entry);
                        if (context.mounted) Navigator.pop(context);
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(userError(error))),
                          );
                        }
                      }
                    },
                    child: const Text('Delete'),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class EntryEditor extends ConsumerStatefulWidget {
  const EntryEditor({
    super.key,
    required this.snapshot,
    this.entry,
    this.duplicate = false,
    required this.initialKind,
    this.initialAccount,
  });
  final LedgerSnapshot snapshot;
  final Entry? entry;
  final bool duplicate;
  final EntryKind initialKind;
  final String? initialAccount;
  @override
  ConsumerState<EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends ConsumerState<EntryEditor> {
  bool monthly = true;
  late EntryKind kind = widget.entry?.kind ?? widget.initialKind;
  late final active = widget.snapshot.accounts
      .where(
        (item) =>
            !item.archived ||
            (!widget.duplicate &&
                (item.id == widget.entry?.accountId ||
                    item.id == widget.entry?.destinationId)),
      )
      .toList();
  late String? sourceId = _initialSource();
  late String? destinationId = widget.entry?.destinationId;
  late String? category = widget.entry?.category;
  late DateTime date = widget.duplicate
      ? DateTime.now()
      : widget.entry?.date ?? DateTime.now();
  late final title = TextEditingController(text: widget.entry?.title);
  late final notes = TextEditingController(text: widget.entry?.notes);
  late final amount = TextEditingController(
    text: widget.entry == null
        ? ''
        : editMinor(
            widget.entry!.minor,
            widget.snapshot.accounts
                .firstWhere((item) => item.id == widget.entry!.accountId)
                .currency,
          ),
  );
  late final received = TextEditingController(
    text: widget.entry?.destinationMinor == null
        ? ''
        : editMinor(
            widget.entry!.destinationMinor!,
            widget.snapshot.accounts
                .firstWhere((item) => item.id == widget.entry!.destinationId)
                .currency,
          ),
  );
  late final splits = [
    for (final split in widget.entry?.splits ?? const <Split>[])
      _SplitField(
        split.category,
        TextEditingController(text: editMinor(split.minor, currency)),
      ),
  ];

  String? _initialSource() {
    for (final id in [
      widget.entry?.accountId,
      widget.initialAccount,
      widget.snapshot.preferences['lastAccount'],
    ]) {
      if (active.any((item) => item.id == id)) return id;
    }
    return active.firstOrNull?.id;
  }

  String get currency =>
      active.where((item) => item.id == sourceId).firstOrNull?.currency ??
      widget.snapshot.currency;

  @override
  void dispose() {
    title.dispose();
    notes.dispose();
    amount.dispose();
    received.dispose();
    for (final split in splits) {
      split.amount.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canRepeat =
        (widget.entry == null || widget.duplicate) &&
        validScheduledKind(kind, false);
    final options = {
      for (final item in active)
        if (item.id != sourceId &&
            (kind == EntryKind.transfer || item.currency == currency) &&
            (kind != EntryKind.debtPayment || item.kind.isLiability))
          item.id: '${item.name} · ${item.currency}',
    };
    final destinationCurrency = active
        .where(
          (item) => options.containsKey(item.id) && item.id == destinationId,
        )
        .firstOrNull
        ?.currency;
    final exchange =
        kind == EntryKind.transfer &&
        destinationCurrency != null &&
        destinationCurrency != currency;
    final categories = {
      for (final name in widget.snapshot.categories) name: name,
    };
    return EditorFrame(
      title: widget.duplicate
          ? 'Duplicate transaction'
          : widget.entry == null
          ? 'New transaction'
          : 'Edit transaction',
      action: 'Save transaction',
      fields: [
        ChoiceField(
          label: 'Transaction type',
          value: kind,
          options: {for (final value in EntryKind.values) value: value.label},
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              kind = value;
              destinationId = null;
              received.clear();
              if (!validScheduledKind(value, false) &&
                  date.isAfter(DateTime.now())) {
                date = DateTime.now();
              }
            });
          },
        ),
        ChoiceField(
          label: 'Account',
          value: sourceId,
          options: {
            for (final item in active)
              item.id: '${item.name} · ${item.currency}',
          },
          onChanged: (value) => setState(() {
            sourceId = value;
            destinationId = null;
            received.clear();
          }),
        ),
        if (kind.acceptsDestination)
          ChoiceField(
            label: kind.requiresDestination
                ? 'Destination account'
                : 'Destination account (optional)',
            value: destinationId,
            options: options,
            onChanged: (value) => setState(() {
              destinationId = value;
              received.clear();
            }),
          ),
        AmountField(
          controller: amount,
          currency: currency,
          label: exchange ? 'Amount sent' : 'Amount',
          signed: kind == EntryKind.adjustment,
        ),
        if (exchange)
          AmountField(
            controller: received,
            currency: destinationCurrency,
            label: 'Amount received',
          ),
        TextField(
          controller: title,
          decoration: const InputDecoration(
            labelText: 'Description or merchant (optional)',
          ),
        ),
        if ((kind.affectsSpending || kind == EntryKind.income) &&
            splits.isEmpty)
          ChoiceField(
            label: 'Category (optional)',
            value: category,
            options: categories,
            onChanged: (value) => setState(() => category = value),
          ),
        if (kind.affectsSpending) ...[
          for (final split in splits)
            Row(
              key: ObjectKey(split),
              children: [
                Expanded(
                  child: ChoiceField(
                    label: 'Split category',
                    value: split.category,
                    options: categories,
                    onChanged: (value) =>
                        setState(() => split.category = value),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AmountField(
                    controller: split.amount,
                    currency: currency,
                  ),
                ),
                IconButton(
                  onPressed: () {
                    setState(() => splits.remove(split));
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => split.amount.dispose(),
                    );
                  },
                  tooltip: 'Remove split',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(
                () =>
                    splits.add(_SplitField(category, TextEditingController())),
              ),
              icon: const Icon(Icons.call_split),
              label: const Text('Add category split'),
            ),
          ),
        ],
        DateField(
          label: canRepeat && monthly ? 'First date' : 'Posting date',
          value: date,
          lastDate: canRepeat && monthly ? null : DateTime.now(),
          onChanged: (value) {
            if (value != null) setState(() => date = value);
          },
        ),
        if (canRepeat)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Repeat monthly'),
            subtitle: const Text(
              'Finora records due entries when you open the app.',
            ),
            value: monthly,
            onChanged: (value) => setState(() {
              monthly = value;
              if (!value && date.isAfter(DateTime.now())) date = DateTime.now();
            }),
          ),
        TextField(
          controller: notes,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Notes (optional)'),
        ),
      ],
      onSave: () async {
        final source = sourceId;
        if (source == null) throw ArgumentError('Choose an account.');
        final entry = Entry(
          id: widget.duplicate ? newId.v4() : widget.entry?.id ?? newId.v4(),
          accountId: source,
          destinationId: kind.acceptsDestination ? destinationId : null,
          destinationMinor: exchange
              ? parseMinor(received.text, destinationCurrency)
              : null,
          kind: kind,
          minor: parseMinor(amount.text, currency),
          date: date,
          title: title.text.trim().isEmpty ? kind.label : title.text,
          notes: notes.text,
          category:
              (kind.affectsSpending || kind == EntryKind.income) &&
                  (!kind.affectsSpending || splits.isEmpty)
              ? category
              : null,
          splits: kind.affectsSpending
              ? [
                  for (final item in splits)
                    Split(
                      item.category ??
                          (throw ArgumentError(
                            'Choose a category for each split.',
                          )),
                      parseMinor(item.amount.text, currency),
                    ),
                ]
              : const [],
        );
        if (canRepeat && monthly) {
          final schedules = await ref.read(recurringRepositoryProvider.future);
          await schedules.saveMonthly(entry);
        } else {
          final repository = await ref.read(repositoryProvider.future);
          await repository.saveEntry(entry);
        }
      },
    );
  }
}

class _SplitField {
  _SplitField(this.category, this.amount);
  String? category;
  final TextEditingController amount;
}
