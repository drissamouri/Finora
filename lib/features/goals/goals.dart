import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import 'goal_simulator.dart';

class GoalsPage extends ConsumerWidget {
  const GoalsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    void add() =>
        showEditor<bool>(context, GoalEditor(currency: snapshot.currency));
    return PageBody(
      children: [
        if (snapshot.goals.isEmpty)
          EmptyPanel(
            icon: Icons.flag_outlined,
            title: 'Save for something specific',
            detail:
                'Set a target and track how much you’ve allocated toward it.',
            action: FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: const Text('Create goal'),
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
  const GoalEditor({super.key, required this.currency});
  final String currency;
  @override
  ConsumerState<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<GoalEditor> {
  final name = TextEditingController(), amount = TextEditingController();
  late String currency = widget.currency;
  DateTime? due;

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'New savings goal',
    action: 'Create goal',
    fields: [
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Goal name'),
      ),
      CurrencyField(
        value: currency,
        onChanged: (value) => setState(() => currency = value),
      ),
      AmountField(
        controller: amount,
        currency: currency,
        label: 'Target amount',
      ),
      DateField(
        label: 'Target date (optional)',
        value: due,
        optional: true,
        onChanged: (value) => setState(() => due = value),
      ),
    ],
    onSave: () async {
      final repository = await ref.read(repositoryProvider.future);
      await repository.addGoal(
        name.text,
        currency,
        parseMinor(amount.text, currency),
        due,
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
              const Text(
                'Allocations reserve money for this goal. Account balances stay the same.',
              ),
              const SizedBox(height: 12),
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
                  'Contribution history',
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
