import 'dart:math' as math;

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
      if (snapshot.activeAccounts.isEmpty) {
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
      error: (_, _) => Center(
        child: Text(
          context.tr(
            'Could not load subscriptions.',
            'تعذّر تحميل الاشتراكات.',
          ),
        ),
      ),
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
                title: context.tr('Track your subscriptions', 'تابع اشتراكاتك'),
                detail: context.tr(
                  'Choose a payment account, amount, and billing frequency.',
                  'اختر حساب الدفع والمبلغ ووتيرة الفوترة.',
                ),
                action: FilledButton.icon(
                  onPressed: edit,
                  icon: const Icon(Icons.add),
                  label: Text(context.tr('Add subscription', 'إضافة اشتراك')),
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
                          context.tr(
                            'Active subscriptions',
                            'الاشتراكات النشطة',
                          ),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          context.tr(
                            '${formatMinor(monthly, snapshot.currency)} monthly equivalent',
                            'المعادل الشهري ${formatMinor(monthly, snapshot.currency)}',
                          ),
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      onPressed: edit,
                      icon: const Icon(Icons.add),
                      label: Text(
                        context.tr('Add subscription', 'إضافة اشتراك'),
                      ),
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
                          '${_cadenceLabel(context, rule.schedule.cadence)} · ${formatMinor(rule.minor, accounts[rule.accountId]!.currency)}${rule.active ? '' : context.tr(' · Paused', ' · متوقف مؤقتاً')}',
                        ),
                        trailing: IconButton(
                          tooltip: context.tr(
                            'Delete ${rule.title}',
                            'حذف ${rule.title}',
                          ),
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
                                    SnackBar(
                                      content: Text(
                                        context.tr(
                                          userError(error),
                                          'تعذّر تسجيل الدفعة. حاول مجدداً.',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            child: Text(
                              context.tr('Record due', 'تسجيل الدفعة المستحقة'),
                            ),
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
      context.tr('Delete ${rule.title}?', 'حذف ${rule.title}؟'),
      context.tr(
        'This removes the payment schedule from Finora. '
            'Previously recorded payments stay in Finora.',
        'يُزال جدول الدفع من Finora. تبقى الدفعات المسجّلة سابقاً في Finora.',
      ),
      context.tr('Delete subscription', 'حذف الاشتراك'),
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final repository = await ref.read(recurringRepositoryProvider.future);
      await repository.deleteSubscription(rule.id);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(userError(error), 'تعذّر حذف الاشتراك. حاول مجدداً.'),
            ),
          ),
        );
      }
    }
  }
}

String _cadenceLabel(BuildContext context, Cadence cadence) =>
    context.tr(cadence.label, switch (cadence) {
      Cadence.daily => 'يومياً',
      Cadence.weekly => 'أسبوعياً',
      Cadence.fortnightly => 'كل أسبوعين',
      Cadence.monthly => 'شهرياً',
      Cadence.quarterly => 'كل ثلاثة أشهر',
      Cadence.yearly => 'سنوياً',
      Cadence.custom => 'فاصل زمني مخصّص بالأيام',
    });

String _categoryLabel(BuildContext context, String category) =>
    context.tr(category, switch (category) {
      'Groceries' => 'البقالة',
      'Dining' => 'المطاعم',
      'Housing' => 'السكن',
      'Utilities' => 'فواتير الخدمات',
      'Transport' => 'النقل',
      'Health' => 'الصحة',
      'Shopping' => 'التسوق',
      'Travel' => 'السفر',
      'Entertainment' => 'الترفيه',
      'Subscriptions' => 'الاشتراكات',
      'Interest' => 'الفوائد',
      'Salary' => 'الراتب',
      'Other income' => 'دخل آخر',
      'Uncategorized' => 'غير مصنّف',
      _ => category,
    });

int? _parseInterval(String text) => int.tryParse(
  text.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
    final digit = match[0]!.codeUnitAt(0);
    final zero = digit >= 0x6f0 ? 0x6f0 : 0x660;
    return (digit - zero).toString();
  }),
);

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
  late final accounts = {
    for (final item in widget.snapshot.activeAccounts) item.id: item,
    for (final item in widget.snapshot.accounts)
      if (!item.archived &&
          (item.id == widget.rule?.accountId ||
              item.id == widget.rule?.destinationId))
        item.id: item,
  }.values.toList();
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
              ? context.tr('Add subscription', 'إضافة اشتراك')
              : context.tr('Edit subscription', 'تعديل الاشتراك')
        : widget.rule == null
        ? context.tr('New recurring payment', 'دفعة متكررة جديدة')
        : context.tr('Edit recurring payment', 'تعديل الدفعة المتكررة'),
    action: widget.subscriptionsOnly
        ? context.tr('Save subscription', 'حفظ الاشتراك')
        : context.tr('Save rule', 'حفظ قاعدة التكرار'),
    fields: [
      TextField(
        controller: name,
        decoration: InputDecoration(labelText: context.tr('Name', 'الاسم')),
      ),
      if (!widget.subscriptionsOnly)
        ChoiceField(
          label: context.tr('Type', 'النوع'),
          value: kind,
          options: {
            EntryKind.income: context.tr(EntryKind.income.label, 'دخل'),
            EntryKind.expense: context.tr(EntryKind.expense.label, 'مصروف'),
          },
          onChanged: (value) {
            if (value != null) setState(() => kind = value);
          },
        ),
      ChoiceField(
        label: context.tr('Account', 'الحساب'),
        value: account,
        options: {for (final item in accounts) item.id: item.name},
        onChanged: (value) {
          if (value != null) setState(() => account = value);
        },
      ),
      AmountField(controller: amount, currency: currency),
      ChoiceField(
        label: context.tr('Category (optional)', 'الفئة (اختياري)'),
        value: category,
        options: {
          for (final item in widget.snapshot.categories)
            item: _categoryLabel(context, item),
        },
        onChanged: (value) => setState(() => category = value),
      ),
      ChoiceField(
        label: context.tr('Frequency', 'وتيرة التكرار'),
        value: cadence,
        options: {
          for (final item in Cadence.values) item: _cadenceLabel(context, item),
        },
        onChanged: (value) {
          if (value != null) setState(() => cadence = value);
        },
      ),
      if (cadence == Cadence.custom)
        TextField(
          controller: interval,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: context.tr('Every how many days?', 'كل كم يوم؟'),
          ),
        ),
      DateField(
        label: context.tr('Start date', 'تاريخ البدء'),
        value: start,
        onChanged: (value) {
          if (value != null) setState(() => start = value);
        },
      ),
      DateField(
        label: context.tr('End date (optional)', 'تاريخ الانتهاء (اختياري)'),
        optional: true,
        value: until,
        onChanged: (value) => setState(() => until = value),
      ),
      if (!widget.subscriptionsOnly && kind == EntryKind.expense)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('Subscription', 'اشتراك')),
          value: subscription,
          onChanged: (value) => setState(() => subscription = value),
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('Active', 'نشط')),
        value: active,
        onChanged: (value) => setState(() => active = value),
      ),
    ],
    onSave: () async {
      final every = cadence == Cadence.custom
          ? _parseInterval(interval.text)
          : 1;
      if (every == null || every < 1 || every > 3650) {
        throw FormatException(
          context.tr(
            'Enter an interval from 1 to 3,650 days.',
            'أدخل فاصلاً زمنياً من ١ إلى ٣٬٦٥٠ يوماً.',
          ),
        );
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
    final locale = context.finoraDateLocale;
    final shortDate = DateFormat.MMMd(locale);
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
                segments: [
                  ButtonSegment(
                    value: _Window.day,
                    label: Text(context.tr('Day', 'يوم')),
                  ),
                  ButtonSegment(
                    value: _Window.week,
                    label: Text(context.tr('Week', 'أسبوع')),
                  ),
                  ButtonSegment(
                    value: _Window.month,
                    label: Text(context.tr('Month', 'شهر')),
                  ),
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
                    tooltip: context.tr('Previous period', 'الفترة السابقة'),
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => move(-1),
                  ),
                  Expanded(
                    child: Text(
                      window == _Window.month
                          ? DateFormat.yMMMM(locale).format(first)
                          : '${shortDate.format(first)}${first == last ? '' : ' – ${shortDate.format(last)}'}',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Next period', 'الفترة التالية'),
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => move(1),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (events.isEmpty && goals.isEmpty)
          EmptyPanel(
            icon: Icons.event_available_outlined,
            title: context.tr('Nothing scheduled', 'لا توجد مواعيد مجدولة'),
            detail: context.tr(
              'Recurring payments and savings target dates appear here.',
              'تظهر هنا الدفعات المتكررة والتواريخ المستهدفة للادخار.',
            ),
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
                          '${shortDate.format(event.date)} · ${formatMinor(event.rule.minor, account.currency)}',
                        ),
                        trailing: posted
                            ? Tooltip(
                                message: context.tr(
                                  'Already recorded',
                                  'مسجّلة بالفعل',
                                ),
                                child: const Icon(Icons.check_circle_outline),
                              )
                            : due && !account.archived
                            ? TextButton(
                                onPressed: () async {
                                  if (!await confirmAction(
                                    context,
                                    context.tr(
                                      'Record this occurrence?',
                                      'تسجيل هذه الدفعة؟',
                                    ),
                                    context.tr(
                                      'It will be added to your transactions.',
                                      'ستُضاف إلى معاملاتك.',
                                    ),
                                    context.tr('Record', 'تسجيل'),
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
                                              content: Text(
                                                context.tr(
                                                  userError(error),
                                                  'تعذّر تسجيل الدفعة. حاول مجدداً.',
                                                ),
                                              ),
                                            ),
                                          );
                                    }
                                  }
                                },
                                child: Text(context.tr('Record', 'تسجيل')),
                              )
                            : null,
                      );
                    },
                  ),
                if (events.length > scrollLimit)
                  TextButton(
                    onPressed: () => setState(() => scrollLimit += 60),
                    child: Text(context.tr('Show more', 'عرض المزيد')),
                  ),
                for (final goal in goals)
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(goal.name),
                    subtitle: Text(
                      context.tr(
                        'Savings target · ${shortDate.format(goal.due!)}',
                        'هدف الادخار · ${shortDate.format(goal.due!)}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
