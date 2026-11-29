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
import '../accounts/accounts.dart';
import 'goal_simulator.dart';

class GoalsPage extends ConsumerWidget {
  const GoalsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final sources = snapshot.accounts
        .where((item) => item.kind.isCash && !item.archived)
        .toList();
    final schedules = ref.watch(recurringProvider).value;
    final fundingByGoal = {
      for (final rule in schedules?.rules ?? const <ScheduledRule>[])
        if (rule.goalId != null) rule.goalId!: rule,
    };
    final activeAccounts = {
      for (final account in snapshot.accounts)
        if (!account.archived) account.id,
    };
    final now = DateTime.now();
    void add() {
      if (sources.isEmpty) {
        showAccountEditor(context, snapshot.currency);
      } else {
        showEditor<bool>(context, GoalEditor(accounts: sources));
      }
    }

    return PageBody(
      children: [
        if (snapshot.goals.isEmpty)
          EmptyPanel(
            icon: Icons.flag_outlined,
            title: 'Save for something specific',
            detail: 'Set a target and move money from an account into goal savings each month.',
            action: FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: Text(sources.isEmpty ? 'Add an account' : 'Create goal'),
            ),
          )
        else ...[
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: const Text('Create goal'),
            ),
          ),
          for (final goal in snapshot.goals)
            GlassPanel(
              child: GoalProgress(
                goal: goal,
                completion: _completionText(
                  goal,
                  fundingByGoal[goal.id],
                  schedules,
                  activeAccounts,
                  now,
                ),
                onTap: () => showGoalDetails(context, goal.id),
              ),
            ),
        ],
      ],
    );
  }
}

class GoalProgress extends StatelessWidget {
  const GoalProgress({
    super.key,
    required this.goal,
    this.completion,
    this.onTap,
  });
  final LedgerGoal goal;
  final String? completion;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weekly = goal.requiredWeekly(DateTime.now());
    final progress = goal.progress.clamp(0.0, 1.0);
    final color = progress == 1 ? positive(context) : theme.colorScheme.primary;
    final percent = '${(goal.allocated * 100 ~/ goal.target).clamp(0, 100)}%';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(goal.name, style: theme.textTheme.titleMedium),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    percent,
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                borderRadius: BorderRadius.circular(8),
                color: color,
                backgroundColor: color.withValues(alpha: .16),
                semanticsLabel: 'Savings goal progress',
                semanticsValue: percent,
              ),
              const SizedBox(height: 7),
              Text(
                '${formatMinor(goal.allocated, goal.currency)} of ${formatMinor(goal.target, goal.currency)} ${goal.savingsAccountId == null ? 'allocated' : 'saved'}',
              ),
              Text(
                goal.remaining == 0
                    ? 'Target reached'
                    : '${formatMinor(goal.remaining, goal.currency)} to go',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: goal.remaining == 0
                      ? color
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (completion != null) Text(completion!),
              if (goal.due != null)
                Text('Target date · ${DateFormat.yMMMd().format(goal.due!)}'),
              if (weekly != null)
                Text(
                  '${formatMinor(weekly, goal.currency)} per week to reach your target',
                ),
            ],
          ),
        ),
        if (onTap != null)
          IconButton(
            onPressed: onTap,
            tooltip: 'Open ${goal.name}',
            icon: const Icon(Icons.chevron_right),
          ),
      ],
    );
  }
}

String? _completionText(
  LedgerGoal goal,
  ScheduledRule? funding,
  RecurringState? schedules,
  Set<String> activeAccounts,
  DateTime now,
) {
  if (funding == null ||
      schedules == null ||
      !funding.autoPost ||
      funding.minor <= 0 ||
      goal.remaining == 0) {
    return null;
  }
  if (!funding.active) return 'Monthly funding paused';
  if (!activeAccounts.contains(funding.accountId) ||
      !activeAccounts.contains(funding.destinationId)) {
    return 'Monthly funding needs active accounts';
  }
  final contributions = (goal.remaining - 1) ~/ funding.minor + 1;
  final date = schedules
      .upcomingGoalContributions(funding, now)
      .skip(contributions - 1)
      .firstOrNull;
  if (date == null) {
    final count = NumberFormat.decimalPattern().format(contributions);
    return '$count monthly contributions remaining';
  }
  final days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  final time = Intl.plural(
    days,
    zero: 'today',
    one: 'in 1 day',
    other: 'in $days days',
  );
  return 'Estimated completion · ${DateFormat.yMMMd().format(date)} ($time)';
}

class GoalEditor extends ConsumerStatefulWidget {
  const GoalEditor({
    super.key,
    required this.accounts,
    this.goal,
    this.funding,
  });
  final List<LedgerAccount> accounts;
  final LedgerGoal? goal;
  final ScheduledRule? funding;
  @override
  ConsumerState<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<GoalEditor> {
  late final name = TextEditingController(text: widget.goal?.name);
  late final amount = TextEditingController(
    text: widget.goal == null ? null : editMinor(widget.goal!.target, currency),
  );
  late final monthly = TextEditingController(
    text: widget.funding == null
        ? null
        : editMinor(widget.funding!.minor, currency),
  );
  late LedgerAccount? source = widget.funding == null
      ? widget.accounts.firstOrNull
      : widget.accounts
            .where((item) => item.id == widget.funding!.accountId)
            .firstOrNull;
  String get currency => widget.goal?.currency ?? source!.currency;
  bool get hasFunding => widget.goal == null || widget.funding != null;
  late DateTime? start = widget.goal == null
      ? Schedule(DateTime.now(), Cadence.monthly)
            .between(
              DateTime.now().add(const Duration(days: 1)),
              DateTime.now().add(const Duration(days: 35)),
            )
            .first
      : widget.funding?.schedule.start;
  late DateTime? due = widget.goal?.due;

  String? get pastFundingNote {
    final date = start;
    final funding = widget.funding;
    if (date == null ||
        date == funding?.schedule.start ||
        date.isAfter(dayOnly(DateTime.now()))) {
      return null;
    }
    if (funding?.active == false) {
      return 'Funding is paused. Past contributions are skipped when you resume.';
    }
    const eligibility =
        'The account needs enough money on each scheduled date and today.';
    return funding == null
        ? 'Finora records eligible contributions through today. $eligibility'
        : 'Finora fills eligible months without a recorded monthly contribution. $eligibility';
  }

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    monthly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.goal == null ? 'New goal' : 'Edit goal',
    action: widget.goal == null ? 'Create goal' : 'Save goal',
    fields: [
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Goal name'),
      ),
      if (hasFunding)
        ChoiceField(
          label: 'Take from account',
          value: source,
          options: {
            for (final account in widget.accounts)
              account: '${account.name} · ${account.currency}',
          },
          onChanged: (value) {
            if (value != null) setState(() => source = value);
          },
        ),
      AmountField(
        controller: amount,
        currency: currency,
        label: 'Target amount',
      ),
      if (hasFunding) ...[
        AmountField(
          controller: monthly,
          currency: currency,
          label: 'Monthly contribution',
        ),
        DateField(
          label: 'First contribution',
          value: start,
          onChanged: (value) {
            if (value != null) setState(() => start = value);
          },
        ),
        if (pastFundingNote case final note?) Text(note),
      ],
      DateField(
        label: 'Target date (optional)',
        value: due,
        optional: true,
        onChanged: (value) => setState(() => due = value),
      ),
    ],
    onSave: () async {
      final target = parseMinor(amount.text, currency);
      final goal = widget.goal;
      if (!hasFunding) {
        final repository = await ref.read(repositoryProvider.future);
        await repository.updateGoal(goal!.id, name.text, target, due);
        return;
      }
      final sourceId = source?.id;
      if (sourceId == null) throw ArgumentError('Choose a funding account.');
      final contribution = parseMinor(monthly.text, currency);
      final repository = await ref.read(recurringRepositoryProvider.future);
      if (goal == null) {
        await repository.saveFundedGoal(
          name: name.text,
          sourceId: sourceId,
          target: target,
          monthly: contribution,
          start: start!,
          due: due,
        );
      } else {
        await repository.updateFundedGoal(
          id: goal.id,
          name: name.text,
          sourceId: sourceId,
          target: target,
          monthly: contribution,
          firstContribution: start,
          due: due,
        );
      }
    },
  );
}

void showGoalDetails(BuildContext parent, String goalId) {
  showEditor<void>(
    parent,
    Consumer(
      builder: (context, ref, _) {
        final snapshot = ref.watch(ledgerProvider).value;
        final goal = snapshot?.goals
            .where((item) => item.id == goalId)
            .firstOrNull;
        if (snapshot == null || goal == null) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Savings goal unavailable.'),
          );
        }
        final history = snapshot.contributions.where(
          (item) => item.goalId == goalId,
        );
        final schedules = ref.watch(recurringProvider).value;
        final funding = schedules?.rules
            .where((rule) => rule.goalId == goal.id)
            .firstOrNull;
        final source = snapshot.accounts
            .where((account) => account.id == funding?.accountId)
            .firstOrNull;
        final savings = snapshot.accounts
            .where((account) => account.id == goal.savingsAccountId)
            .firstOrNull;
        final now = DateTime.now();
        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                ),
              ),
              GoalProgress(
                goal: goal,
                completion: _completionText(goal, funding, schedules, {
                  if (source != null && !source.archived) source.id,
                  if (savings != null && !savings.archived) savings.id,
                }, now),
              ),
              const SizedBox(height: 12),
              Text(
                funding == null
                    ? goal.savingsAccountId == null
                          ? 'Allocations reserve money for this goal.'
                          : 'Loading monthly funding…'
                    : '${formatMinor(funding.minor, goal.currency)} monthly from ${source?.name ?? 'the selected account'}.',
              ),
              if (funding != null)
                const Text(
                  'Finora skips a contribution if the account lacks funds.',
                ),
              const SizedBox(height: 12),
              if (funding != null || goal.savingsAccountId == null)
                OutlinedButton.icon(
                  onPressed: () => showEditor<bool>(
                    context,
                    GoalEditor(
                      goal: goal,
                      funding: funding,
                      accounts: [
                        ?source,
                        for (final account in snapshot.accounts)
                          if (account.id != source?.id &&
                              account.id != goal.savingsAccountId &&
                              !account.archived &&
                              account.kind.isCash &&
                              account.currency == goal.currency)
                            account,
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit goal'),
                ),
              if (funding != null)
                FilledButton.tonal(
                  onPressed: () async {
                    final repository = await ref.read(
                      recurringRepositoryProvider.future,
                    );
                    await repository.setActive(funding.id, !funding.active);
                    if (!funding.active) {
                      await repository.postDue(DateTime.now());
                    }
                  },
                  child: Text(
                    funding.active
                        ? 'Pause monthly funding'
                        : 'Resume monthly funding',
                  ),
                )
              else if (goal.savingsAccountId == null)
                FilledButton.tonal(
                  onPressed: () =>
                      showEditor<bool>(context, ContributionEditor(goal: goal)),
                  child: const Text('Allocate or withdraw'),
                ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () =>
                    showEditor<void>(context, GoalSimulator(goal: goal)),
                child: const Text('Simulate contributions'),
              ),
              if (savings != null)
                TextButton.icon(
                  onPressed: () => showAccountDetails(context, savings.id),
                  icon: const Icon(Icons.savings_outlined),
                  label: const Text('Manage savings account'),
                ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () async {
                  final confirmed = await confirmAction(
                    context,
                    'Delete ${goal.name}?',
                    'This permanently deletes the goal and its contribution history and stops monthly funding. Any linked savings account and recorded transfers stay in Finora.',
                    'Delete goal',
                    destructive: true,
                  );
                  if (!confirmed || !context.mounted) return;
                  try {
                    final repository = await ref.read(
                      repositoryProvider.future,
                    );
                    await repository.deleteGoal(goal.id);
                    if (context.mounted &&
                        ModalRoute.of(context)?.isCurrent == true) {
                      Navigator.pop(context);
                    }
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(userError(error))));
                    }
                  }
                },
                child: const Text('Delete goal'),
              ),
              if (history.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  funding == null
                      ? 'Contribution history'
                      : 'Scheduled funding history',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final item in history)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      item.minor < 0
                          ? 'Withdrawal'
                          : goal.savingsAccountId == null
                          ? 'Allocation'
                          : 'Contribution',
                    ),
                    subtitle: Text(
                      DateFormat.yMMMd().format(DateTime.parse(item.postedOn)),
                    ),
                    trailing: Text(formatMinor(item.minor, goal.currency)),
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );
}

class ContributionEditor extends ConsumerStatefulWidget {
  const ContributionEditor({super.key, required this.goal});
  final LedgerGoal goal;
  @override
  ConsumerState<ContributionEditor> createState() => _ContributionEditorState();
}

class _ContributionEditorState extends ConsumerState<ContributionEditor> {
  final amount = TextEditingController();
  bool withdrawal = false;
  DateTime date = DateTime.now();

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Update goal allocation',
    action: 'Save allocation',
    fields: [
      ChoiceField(
        label: 'Action',
        value: withdrawal,
        options: const {false: 'Allocate', true: 'Withdraw allocation'},
        onChanged: (value) {
          if (value != null) setState(() => withdrawal = value);
        },
      ),
      AmountField(controller: amount, currency: widget.goal.currency),
      DateField(
        label: 'Date',
        value: date,
        lastDate: DateTime.now(),
        onChanged: (value) {
          if (value != null) setState(() => date = value);
        },
      ),
    ],
    onSave: () async {
      final value = parseMinor(amount.text, widget.goal.currency);
      if (value <= 0) {
        throw const FormatException('Enter an amount greater than zero.');
      }
      final repository = await ref.read(repositoryProvider.future);
      await repository.contribute(
        widget.goal.id,
        withdrawal ? -value : value,
        date,
      );
    },
  );
}
