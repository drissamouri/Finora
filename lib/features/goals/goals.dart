import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/finora_data.dart';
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
    final sources = snapshot.activeAccounts
        .where((item) => item.kind.isCash)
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
            title: context.tr(
              'Save for something specific',
              'ادخر من أجل هدف محدد',
            ),
            detail: context.tr(
              'Set a target and move money from an account into goal savings each month.',
              'حدّد هدفاً وحوّل مبلغاً من أحد حساباتك إلى مدخرات الهدف كل شهر.',
            ),
            action: FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: Text(
                sources.isEmpty
                    ? context.tr('Add an account', 'إضافة حساب')
                    : context.tr('Create goal', 'إنشاء هدف'),
              ),
            ),
          )
        else ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.tonalIcon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Create goal', 'إنشاء هدف')),
            ),
          ),
          for (final goal in snapshot.goals)
            GlassPanel(
              child: GoalProgress(
                goal: goal,
                completion: _completionText(
                  context,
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
    final percentValue = (goal.allocated * 100 ~/ goal.target).clamp(0, 100);
    final locale = context.finoraDateLocale;
    final percent = context.tr(
      '$percentValue%',
      NumberFormat.percentPattern(locale).format(percentValue / 100),
    );
    final allocated = formatMinor(goal.allocated, goal.currency);
    final target = formatMinor(goal.target, goal.currency);
    final remaining = formatMinor(goal.remaining, goal.currency);
    final due = goal.due == null
        ? null
        : DateFormat.yMMMd(locale).format(goal.due!);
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
                semanticsLabel: context.tr(
                  'Savings goal progress',
                  'تقدّم هدف الادخار',
                ),
                semanticsValue: percent,
              ),
              const SizedBox(height: 7),
              Text(
                goal.savingsAccountId == null
                    ? context.tr(
                        '$allocated of $target allocated',
                        'تم تخصيص $allocated من أصل $target',
                      )
                    : context.tr(
                        '$allocated of $target saved',
                        'تم ادخار $allocated من أصل $target',
                      ),
              ),
              Text(
                goal.remaining == 0
                    ? context.tr('Target reached', 'تم تحقيق الهدف')
                    : context.tr('$remaining to go', 'المتبقي $remaining'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: goal.remaining == 0
                      ? color
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (completion != null) Text(completion!),
              if (due != null)
                Text(
                  context.tr('Target date · $due', 'التاريخ المستهدف · $due'),
                ),
              if (weekly != null)
                Text(
                  context.tr(
                    '${formatMinor(weekly, goal.currency)} per week to reach your target',
                    '${formatMinor(weekly, goal.currency)} أسبوعياً لتحقيق هدفك',
                  ),
                ),
            ],
          ),
        ),
        if (onTap != null)
          IconButton(
            onPressed: onTap,
            tooltip: context.tr('Open ${goal.name}', 'فتح ${goal.name}'),
            icon: const Icon(Icons.chevron_right),
          ),
      ],
    );
  }
}

String? _completionText(
  BuildContext context,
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
  if (!funding.active) {
    return context.tr('Monthly funding paused', 'التمويل الشهري متوقف مؤقتاً');
  }
  if (!activeAccounts.contains(funding.accountId) ||
      !activeAccounts.contains(funding.destinationId)) {
    return context.tr(
      'Monthly funding needs active accounts',
      'يتطلب التمويل الشهري حسابات نشطة',
    );
  }
  final contributions = (goal.remaining - 1) ~/ funding.minor + 1;
  final date = schedules
      .upcomingGoalContributions(funding, now)
      .skip(contributions - 1)
      .firstOrNull;
  final locale = context.finoraDateLocale;
  final number = NumberFormat.decimalPattern(locale);
  if (date == null) {
    final count = number.format(contributions);
    return context.tr(
      '$count monthly contributions remaining',
      'المساهمات الشهرية المتبقية: $count',
    );
  }
  final days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  final time = context.tr(
    Intl.plural(
      days,
      locale: 'en',
      zero: 'today',
      one: 'in 1 day',
      other: 'in $days days',
    ),
    switch (days) {
      0 => 'اليوم',
      1 => 'خلال يوم واحد',
      2 => 'خلال يومين',
      >= 3 && <= 10 => 'خلال ${number.format(days)} أيام',
      _ => 'خلال ${number.format(days)} يوماً',
    },
  );
  final completion = DateFormat.yMMMd(locale).format(date);
  return context.tr(
    'Estimated completion · $completion ($time)',
    'الاكتمال المقدّر · $completion ($time)',
  );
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

  String? pastFundingNote(BuildContext context) {
    final date = start;
    final funding = widget.funding;
    if (date == null ||
        date == funding?.schedule.start ||
        date.isAfter(dayOnly(DateTime.now()))) {
      return null;
    }
    if (funding?.active == false) {
      return context.tr(
        'Funding is paused. Past contributions are skipped when you resume.',
        'التمويل متوقف مؤقتاً. تُتخطى المساهمات السابقة عند الاستئناف.',
      );
    }
    final eligibility = context.tr(
      'The account needs enough money on each scheduled date and today.',
      'يجب أن يكون رصيد الحساب كافياً في كل تاريخ مجدول وفي تاريخ اليوم.',
    );
    return funding == null
        ? context.tr(
            'Finora records eligible contributions through today. $eligibility',
            'يسجّل Finora المساهمات المستوفية للشروط حتى اليوم. $eligibility',
          )
        : context.tr(
            'Finora fills eligible months without a recorded monthly contribution. $eligibility',
            'يسجّل Finora المساهمات الشهرية المستوفية للشروط في الأشهر التي لم تُسجَّل فيها مساهمة. $eligibility',
          );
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
    title: widget.goal == null
        ? context.tr('New goal', 'هدف جديد')
        : context.tr('Edit goal', 'تعديل الهدف'),
    action: widget.goal == null
        ? context.tr('Create goal', 'إنشاء هدف')
        : context.tr('Save goal', 'حفظ الهدف'),
    fields: [
      TextField(
        controller: name,
        decoration: InputDecoration(
          labelText: context.tr('Goal name', 'اسم الهدف'),
        ),
      ),
      if (hasFunding)
        ChoiceField(
          label: context.tr('Take from account', 'الخصم من حساب'),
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
        label: context.tr('Target amount', 'المبلغ المستهدف'),
      ),
      if (hasFunding) ...[
        AmountField(
          controller: monthly,
          currency: currency,
          label: context.tr('Monthly contribution', 'المساهمة الشهرية'),
        ),
        DateField(
          label: context.tr('First contribution', 'أول مساهمة'),
          value: start,
          onChanged: (value) {
            if (value != null) setState(() => start = value);
          },
        ),
        if (pastFundingNote(context) case final note?) Text(note),
      ],
      DateField(
        label: context.tr(
          'Target date (optional)',
          'التاريخ المستهدف (اختياري)',
        ),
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
      if (sourceId == null) {
        throw ArgumentError(
          context.tr('Choose a funding account.', 'اختر حساباً للتمويل.'),
        );
      }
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
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.tr('Savings goal unavailable.', 'هدف الادخار غير متاح.'),
            ),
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
        final locale = context.finoraDateLocale;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: context.tr('Close', 'إغلاق'),
                  icon: const Icon(Icons.close),
                ),
              ),
              GoalProgress(
                goal: goal,
                completion: _completionText(context, goal, funding, schedules, {
                  if (source != null && !source.archived) source.id,
                  if (savings != null && !savings.archived) savings.id,
                }, now),
              ),
              const SizedBox(height: 12),
              Text(
                funding == null
                    ? goal.savingsAccountId == null
                          ? context.tr(
                              'Allocations reserve money for this goal.',
                              'تُخصّص مبالغ لهذا الهدف.',
                            )
                          : context.tr(
                              'Loading monthly funding…',
                              'جارٍ تحميل التمويل الشهري…',
                            )
                    : context.tr(
                        '${formatMinor(funding.minor, goal.currency)} monthly from ${source?.name ?? 'the selected account'}.',
                        '${formatMinor(funding.minor, goal.currency)} شهرياً من ${source?.name ?? 'الحساب المحدد'}.',
                      ),
              ),
              if (funding != null)
                Text(
                  context.tr(
                    'Finora skips a contribution if the account lacks funds.',
                    'يتخطى Finora المساهمة إذا كان رصيد الحساب غير كافٍ.',
                  ),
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
                        for (final account in snapshot.activeAccounts)
                          if (account.id != source?.id &&
                              account.kind.isCash &&
                              account.currency == goal.currency)
                            account,
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(context.tr('Edit goal', 'تعديل الهدف')),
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
                        ? context.tr(
                            'Pause monthly funding',
                            'إيقاف التمويل الشهري مؤقتاً',
                          )
                        : context.tr(
                            'Resume monthly funding',
                            'استئناف التمويل الشهري',
                          ),
                  ),
                )
              else if (goal.savingsAccountId == null)
                FilledButton.tonal(
                  onPressed: () =>
                      showEditor<bool>(context, ContributionEditor(goal: goal)),
                  child: Text(
                    context.tr('Allocate or withdraw', 'تخصيص أو سحب مبلغ'),
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () =>
                    showEditor<void>(context, GoalSimulator(goal: goal)),
                child: Text(
                  context.tr('Simulate contributions', 'محاكاة المساهمات'),
                ),
              ),
              if (savings != null &&
                  !savings.archived &&
                  goal.allocated > 0 &&
                  snapshot.activeAccounts.any(
                    (account) =>
                        account.kind.isCash &&
                        account.currency == goal.currency,
                  ))
                TextButton.icon(
                  onPressed: () => showEditor<bool>(
                    context,
                    _GoalWithdrawal(
                      goal: goal,
                      accounts: snapshot.activeAccounts
                          .where(
                            (account) =>
                                account.kind.isCash &&
                                account.currency == goal.currency,
                          )
                          .toList(),
                      sourceId: source?.id,
                    ),
                  ),
                  icon: const Icon(Icons.savings_outlined),
                  label: Text(
                    context.tr('Withdraw from goal', 'السحب من الهدف'),
                  ),
                ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () async {
                  final confirmed = await confirmAction(
                    context,
                    context.tr('Delete ${goal.name}?', 'حذف ${goal.name}؟'),
                    context.tr(
                      'This permanently deletes the goal and its contribution history and stops monthly funding. Any linked savings account and recorded transfers stay in Finora.',
                      'يؤدي هذا إلى حذف الهدف وسجل مساهماته نهائياً وإيقاف التمويل الشهري. يبقى أي حساب ادخار مرتبط وأي تحويلات مسجّلة في Finora.',
                    ),
                    context.tr('Delete goal', 'حذف الهدف'),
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
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            context.tr(
                              userError(error),
                              'تعذّر حذف الهدف. حاول مجدداً.',
                            ),
                          ),
                        ),
                      );
                    }
                  }
                },
                child: Text(context.tr('Delete goal', 'حذف الهدف')),
              ),
              if (history.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  funding == null
                      ? context.tr('Contribution history', 'سجل المساهمات')
                      : context.tr(
                          'Scheduled funding history',
                          'سجل التمويل المجدول',
                        ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final item in history)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      item.minor < 0
                          ? context.tr('Withdrawal', 'سحب')
                          : goal.savingsAccountId == null
                          ? context.tr('Allocation', 'تخصيص')
                          : context.tr('Contribution', 'مساهمة'),
                    ),
                    subtitle: Text(
                      DateFormat.yMMMd(locale)
                          .format(DateTime.parse(item.postedOn)),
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

class _GoalWithdrawal extends ConsumerStatefulWidget {
  const _GoalWithdrawal({
    required this.goal,
    required this.accounts,
    required this.sourceId,
  });

  final LedgerGoal goal;
  final List<LedgerAccount> accounts;
  final String? sourceId;

  @override
  ConsumerState<_GoalWithdrawal> createState() => _GoalWithdrawalState();
}

class _GoalWithdrawalState extends ConsumerState<_GoalWithdrawal> {
  final amount = TextEditingController();
  late String accountId =
      widget.accounts
          .where((account) => account.id == widget.sourceId)
          .firstOrNull
          ?.id ??
      widget.accounts.first.id;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: context.tr('Withdraw from goal', 'السحب من الهدف'),
    action: context.tr('Withdraw', 'سحب'),
    fields: [
      ChoiceField(
        label: context.tr('Return to account', 'إعادة إلى الحساب'),
        value: accountId,
        options: {
          for (final account in widget.accounts) account.id: account.name,
        },
        onChanged: (value) {
          if (value != null) setState(() => accountId = value);
        },
      ),
      AmountField(controller: amount, currency: widget.goal.currency),
    ],
    onSave: () async {
      final minor = parseMinor(amount.text, widget.goal.currency);
      final repository = await ref.read(recurringRepositoryProvider.future);
      await repository.withdrawFromGoal(widget.goal.id, accountId, minor);
    },
  );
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
    title: context.tr('Update goal allocation', 'تحديث المبلغ المخصّص للهدف'),
    action: context.tr('Save allocation', 'حفظ التخصيص'),
    fields: [
      ChoiceField(
        label: context.tr('Action', 'الإجراء'),
        value: withdrawal,
        options: {
          false: context.tr('Allocate', 'تخصيص مبلغ'),
          true: context.tr('Withdraw allocation', 'سحب مبلغ مخصّص'),
        },
        onChanged: (value) {
          if (value != null) setState(() => withdrawal = value);
        },
      ),
      AmountField(controller: amount, currency: widget.goal.currency),
      DateField(
        label: context.tr('Date', 'التاريخ'),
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
        throw FormatException(
          context.tr(
            'Enter an amount greater than zero.',
            'أدخل مبلغاً أكبر من الصفر.',
          ),
        );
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
