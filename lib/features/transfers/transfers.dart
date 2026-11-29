import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/planning.dart';
import '../../core/recurring_repository.dart';
import '../transactions/transactions.dart';

class TransfersPage extends ConsumerStatefulWidget {
  const TransfersPage({super.key});

  @override
  ConsumerState<TransfersPage> createState() => _TransfersPageState();
}

class _TransfersPageState extends ConsumerState<TransfersPage> {
  DateTime month = monthOnly(DateTime.now());
  int limit = 60;

  void moveMonth(int direction) => setState(() {
    month = DateTime(month.year, month.month + direction);
    limit = 60;
  });

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(ledgerProvider);
    final schedules = ref.watch(recurringProvider);
    final today = dayOnly(DateTime.now());
    final theme = Theme.of(context);
    return snapshot.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load transfers.')),
      data: (snapshot) {
        final accounts = {for (final item in snapshot.accounts) item.id: item};
        final posted = snapshot.entries
            .where(
              (entry) =>
                  entry.kind == EntryKind.transfer &&
                  monthOnly(entry.date) == month,
            )
            .toList();
        return PageBody(
          children: [
            if (snapshot.accounts.where((item) => !item.archived).length < 2)
              const GlassPanel(
                child: Text('Add two active accounts to make a transfer.'),
              ),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Monthly schedules', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  schedules.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => const Text('Could not load schedules.'),
                    data: (state) {
                      final rules = state.rules
                          .where(
                            (rule) =>
                                rule.kind == EntryKind.transfer &&
                                rule.schedule.cadence == Cadence.monthly &&
                                accounts.containsKey(rule.accountId) &&
                                accounts.containsKey(rule.destinationId),
                          )
                          .toList();
                      if (rules.isEmpty) {
                        return const Text('No monthly transfers scheduled.');
                      }
                      return Column(
                        children: [
                          for (final rule in rules)
                            _TransferScheduleTile(
                              rule: rule,
                              source: accounts[rule.accountId]!,
                              destination: accounts[rule.destinationId]!,
                              today: today,
                              state: state,
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Posted transfers', style: theme.textTheme.titleLarge),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous month',
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => moveMonth(-1),
                      ),
                      Expanded(
                        child: Text(
                          DateFormat.yMMMM().format(month),
                          style: theme.textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next month',
                        icon: const Icon(Icons.chevron_right),
                        onPressed: month.isBefore(monthOnly(today))
                            ? () => moveMonth(1)
                            : null,
                      ),
                    ],
                  ),
                  if (posted.isEmpty)
                    const Text('No transfers posted this month.')
                  else
                    for (final entry in posted.take(limit))
                      EntryTile(
                        entry: entry,
                        snapshot: snapshot,
                        subtitle:
                            '${DateFormat.MMMd().format(entry.date)} · '
                            '${accounts[entry.accountId]!.name} → '
                            '${accounts[entry.destinationId]!.name}',
                      ),
                  if (posted.length > limit)
                    TextButton(
                      onPressed: () => setState(() => limit += 60),
                      child: const Text('Show more'),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TransferScheduleTile extends StatelessWidget {
  const _TransferScheduleTile({
    required this.rule,
    required this.source,
    required this.destination,
    required this.today,
    required this.state,
  });

  final ScheduledRule rule;
  final LedgerAccount source, destination;
  final DateTime today;
  final RecurringState state;

  @override
  Widget build(BuildContext context) {
    final first = rule.schedule.start.isAfter(today)
        ? rule.schedule.start
        : today;
    final next =
        state.nextManualDue(rule, today) ??
        rule.schedule
            .between(first, DateTime(first.year, first.month + 2, 0))
            .where((date) => !state.isPosted(rule, date))
            .firstOrNull;
    final amount = formatMinor(rule.minor, source.currency);
    final received = rule.destinationMinor;
    final status = !rule.active
        ? 'Paused'
        : source.archived || destination.archived
        ? 'Account archived'
        : next == null
        ? 'Ended'
        : 'Next ${DateFormat.yMMMd().format(next)}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_repeat),
      title: Text(rule.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${source.name} → ${destination.name}\n'
        '$amount${received == null ? '' : ' → ${formatMinor(received, destination.currency)}'}\n'
        '${rule.goalId == null ? '' : 'Goal funding · '}$status',
      ),
    );
  }
}
