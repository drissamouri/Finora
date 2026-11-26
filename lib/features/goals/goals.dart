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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.flag_outlined,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(goal.name, style: theme.textTheme.titleMedium),
            ),
            if (onTap != null)
              IconButton(
                onPressed: onTap,
                tooltip: 'Open ${goal.name}',
                icon: const Icon(Icons.chevron_right),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${formatMinor(goal.allocated, goal.currency)} of ${formatMinor(goal.target, goal.currency)}',
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: goal.progress.clamp(0.0, 1.0),
          minHeight: 7,
          borderRadius: BorderRadius.circular(8),
          color: goal.progress >= 1
              ? positive(context)
              : theme.colorScheme.primary,
          semanticsLabel: 'Savings goal progress',
        ),
        const SizedBox(height: 8),
        Text(
          goal.remaining == 0
              ? 'Target reached'
              : '${(goal.progress * 100).toStringAsFixed(0)}% funded · ${formatMinor(goal.remaining, goal.currency)} to go',
          style: TextStyle(
            color: goal.remaining == 0
                ? positive(context)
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
