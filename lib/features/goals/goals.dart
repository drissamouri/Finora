import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/planning.dart';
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
                onTap: () => showGoalDetails(context, goal.id),
              ),
            ),
        ],
      ],
    );
  }
}

class GoalProgress extends StatelessWidget {
  const GoalProgress({super.key, required this.goal, this.onTap});
  final LedgerGoal goal;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weekly = goal.requiredWeekly(DateTime.now());
    final progress = goal.progress.clamp(0.0, 1.0);
    final color = progress == 1 ? positive(context) : theme.colorScheme.primary;
    final percent = '${(progress * 100).round()}%';
    return Row(
      children: [
        Semantics(
          label: 'Savings goal progress',
          value: percent,
          excludeSemantics: true,
          child: SizedBox.square(
            dimension: 64,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  color: color,
                  backgroundColor: color.withValues(alpha: .16),
                ),
                Center(
                  child: Text(
                    percent,
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(goal.name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 3),
              Text(
                '${formatMinor(goal.allocated, goal.currency)} of ${formatMinor(goal.target, goal.currency)}',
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

class GoalEditor extends ConsumerStatefulWidget {
  const GoalEditor({super.key, required this.accounts});
  final List<LedgerAccount> accounts;
  @override
  ConsumerState<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<GoalEditor> {
  final name = TextEditingController(),
      amount = TextEditingController(),
      monthly = TextEditingController();
  late LedgerAccount source = widget.accounts.first;
  late DateTime start = Schedule(DateTime.now(), Cadence.monthly)
      .between(
        DateTime.now().add(const Duration(days: 1)),
        DateTime.now().add(const Duration(days: 35)),
      )
      .first;
  DateTime? due;

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    monthly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'New goal',
    action: 'Create goal',
    fields: [
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Goal name'),
      ),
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
        currency: source.currency,
        label: 'Target amount',
      ),
      AmountField(
        controller: monthly,
        currency: source.currency,
        label: 'Monthly contribution',
      ),
      DateField(
        label: 'First contribution',
        value: start,
        onChanged: (value) {
          if (value != null) setState(() => start = value);
        },
      ),
      DateField(
        label: 'Target date (optional)',
        value: due,
        optional: true,
        onChanged: (value) => setState(() => due = value),
      ),
    ],
    onSave: () async {
      final repository = await ref.read(recurringRepositoryProvider.future);
      await repository.saveFundedGoal(
        name: name.text,
        sourceId: source.id,
        target: parseMinor(amount.text, source.currency),
        monthly: parseMinor(monthly.text, source.currency),
        start: start,
        due: due,
      );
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
            .where((account) => account.id == funding?.destinationId)
            .firstOrNull;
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
              GoalProgress(goal: goal),
              const SizedBox(height: 12),
              Text(
                funding == null
                    ? 'Allocations reserve money for this goal.'
                    : '${formatMinor(funding.minor, goal.currency)} monthly from ${source?.name ?? 'the selected account'}.',
              ),
              if (funding != null)
                const Text(
                  'Finora skips a contribution if the account lacks funds.',
                ),
              const SizedBox(height: 12),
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
              else if (schedules != null)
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
                    'This permanently deletes the goal and its contribution history and stops monthly funding. Any linked savings account and recorded transfers stay in your ledger.',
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
                    title: Text(item.minor > 0 ? 'Allocation' : 'Withdrawal'),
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
