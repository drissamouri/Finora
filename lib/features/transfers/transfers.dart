import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/finora_data.dart';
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
    final locale = context.finoraDateLocale;
    return snapshot.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: Text(
          context.tr('Could not load transfers.', 'تعذّر تحميل التحويلات.'),
        ),
      ),
      data: (snapshot) {
        final accounts = {for (final item in snapshot.accounts) item.id: item};
        final posted = snapshot.entries
            .where(
              (entry) =>
                  entry.kind == EntryKind.transfer &&
                  monthOnly(entry.date) == month,
            )
            .toList();
        final addLabel = context.tr('Add transfer', 'إضافة تحويل');
        return PageBody(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Tooltip(
                message: addLabel,
                child: FilledButton.tonalIcon(
                  onPressed: () => showEntryEditor(
                    context,
                    ref,
                    snapshot,
                    initialKind: EntryKind.transfer,
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: Text(addLabel),
                ),
              ),
            ),
            if (snapshot.activeAccounts.length < 2)
              GlassPanel(
                child: Text(
                  context.tr(
                    'Add two active accounts to make a transfer.',
                    'أضف حسابين نشطين لإجراء تحويل.',
                  ),
                ),
              ),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(
                      'Monthly schedules',
                      'التحويلات الشهرية المجدولة',
                    ),
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  schedules.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => Text(
                      context.tr(
                        'Could not load schedules.',
                        'تعذّر تحميل التحويلات المجدولة.',
                      ),
                    ),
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
                        return Text(
                          context.tr(
                            'No monthly transfers scheduled.',
                            'لا توجد تحويلات شهرية مجدولة.',
                          ),
                        );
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
                  Text(
                    context.tr('Posted transfers', 'التحويلات المسجّلة'),
                    style: theme.textTheme.titleLarge,
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: context.tr('Previous month', 'الشهر السابق'),
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => moveMonth(-1),
                      ),
                      Expanded(
                        child: Text(
                          DateFormat.yMMMM(locale).format(month),
                          style: theme.textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('Next month', 'الشهر التالي'),
                        icon: const Icon(Icons.chevron_right),
                        onPressed: month.isBefore(monthOnly(today))
                            ? () => moveMonth(1)
                            : null,
                      ),
                    ],
                  ),
                  if (posted.isEmpty)
                    Text(
                      context.tr(
                        'No transfers posted this month.',
                        'لا توجد تحويلات مسجّلة هذا الشهر.',
                      ),
                    )
                  else
                    for (final entry in posted.take(limit))
                      EntryTile(
                        entry: entry,
                        snapshot: snapshot,
                        subtitle:
                            '${DateFormat.MMMd(locale).format(entry.date)} · '
                            '${transferRoute(context, accounts[entry.accountId]!.name, accounts[entry.destinationId]!.name)}',
                      ),
                  if (posted.length > limit)
                    TextButton(
                      onPressed: () => setState(() => limit += 60),
                      child: Text(context.tr('Show more', 'عرض المزيد')),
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
    final received = rule.destinationMinor == null
        ? null
        : formatMinor(rule.destinationMinor!, destination.currency);
    final amounts = received == null
        ? amount
        : context.tr(
            '$amount → $received',
            'المُرسَل $amount · المستلَم $received',
          );
    final nextDate = next == null
        ? null
        : DateFormat.yMMMd(context.finoraDateLocale).format(next);
    final status = !rule.active
        ? context.tr('Paused', 'متوقف مؤقتاً')
        : source.archived || destination.archived
        ? context.tr('Account archived', 'الحساب مؤرشف')
        : nextDate == null
        ? context.tr('Ended', 'انتهى الجدول')
        : context.tr('Next $nextDate', 'التالي $nextDate');
    final funding = rule.goalId == null
        ? ''
        : context.tr('Goal funding · ', 'تمويل الهدف · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_repeat),
      title: Text(rule.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${transferRoute(context, source.name, destination.name)}\n'
        '$amounts\n'
        '$funding$status',
      ),
    );
  }
}
