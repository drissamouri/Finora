import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/finora_data.dart';
import '../../core/money.dart';
import '../dashboard/dashboard.dart';

class AnalyticsPage extends ConsumerWidget {
  const AnalyticsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final now = DateTime.now();
    final month = DateFormat.yMMMM(context.finoraDateLocale).format(now);
    final report = snapshot.currencyReport(now);
    final activity = report.activity;
    final previous = snapshot
        .currencyReport(DateTime(now.year, now.month, 0))
        .activity;
    final merchants = activity?.byDescription ?? const <String, int>{};
    final top = merchants.entries.where((item) => item.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final savingsRate = activity?.savingsRate;
    return PageBody(
      children: [
        CashFlowCard(snapshot: snapshot),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('Planning tools', 'أدوات التخطيط'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ListTile(
                leading: const Icon(Icons.pie_chart_outline_rounded),
                title: Text(context.tr('Budgets', 'الميزانيات')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/budgets'),
              ),
              ListTile(
                leading: const Icon(Icons.timeline_rounded),
                title: Text(context.tr('Financial planner', 'المخطّط المالي')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/planner'),
              ),
            ],
          ),
        ),
        SpendingCard(
          currency: snapshot.currency,
          categories: activity?.byCategory ?? const {},
          issue: report.activityIssue,
        ),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr(
                  'Financial health · $month',
                  'الصحة المالية · $month',
                ),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                context.tr(
                  'Combined in ${snapshot.currency}',
                  'الإجمالي بعملة ${snapshot.currency}',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('Savings rate', 'معدل الادخار')),
                subtitle: Text(
                  context.tr(
                    'Net cash flow divided by recorded income',
                    'صافي التدفق النقدي مقسومًا على الدخل المسجّل',
                  ),
                ),
                trailing: Text(
                  savingsRate == null
                      ? '—'
                      : '${(savingsRate * 100).toStringAsFixed(1)}%',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.tr(
                    'Expense-to-income ratio',
                    'نسبة المصروفات إلى الدخل',
                  ),
                ),
                subtitle: Text(
                  context.tr(
                    'Recorded spending divided by recorded income',
                    'الإنفاق المسجّل مقسومًا على الدخل المسجّل',
                  ),
                ),
                trailing: Text(
                  activity == null || activity.income == 0
                      ? '—'
                      : '${(activity.expenses * 100 / activity.income).toStringAsFixed(1)}%',
                ),
              ),
              if (activity != null && previous != null && previous.expenses > 0)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    context.tr(
                      'Spending compared with last month',
                      'الإنفاق مقارنة بالشهر الماضي',
                    ),
                  ),
                  subtitle: Text(
                    context.tr(
                      'This month to date compared with the full previous month',
                      'الإنفاق حتى اليوم مقارنةً بإجمالي الشهر الماضي',
                    ),
                  ),
                  trailing: Text(
                    '${((activity.expenses - previous.expenses) * 100 / previous.expenses).toStringAsFixed(1)}%',
                  ),
                ),
            ],
          ),
        ),
        if (top.isNotEmpty)
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr('Spending by description', 'الإنفاق حسب الوصف'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final item in top.take(8))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.categoryLabel(item.key)),
                    trailing: Text(formatMinor(item.value, snapshot.currency)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});
  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  DateTime month = monthOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final end = DateTime(month.year, month.month + 1, 0);
    final now = DateTime.now();
    final through = end.isAfter(now) ? now : end;
    final report = snapshot.currencyReport(through);
    final balances = report.balances;
    final activity = report.activity;
    final rows = [
      ('Income', 'الدخل', activity?.income),
      (
        'Spending net of refunds',
        'الإنفاق بعد المبالغ المستردّة',
        activity?.expenses,
      ),
      ('Net cash flow', 'صافي التدفق النقدي', activity?.cashFlow),
      ('Assets', 'الأصول', balances?.assets),
      ('Liabilities', 'الالتزامات', balances?.liabilities),
      ('Net worth', 'صافي الثروة', balances?.netWorth),
    ];
    final theme = Theme.of(context);

    Future<void> export() async {
      if (!await confirmAction(
        context,
        context.tr('Export unencrypted report?', 'تصدير التقرير دون تشفير؟'),
        context.tr(
          'The CSV contains financial totals in readable text.',
          'يحتوي ملف CSV على الإجماليات المالية بنص يمكن قراءته.',
        ),
        context.tr('Export', 'تصدير'),
      )) {
        return;
      }
      if (!context.mounted) return;
      try {
        final csv = [
          'Metric,Amount,Currency,Period',
          for (final (label, _, amount) in rows)
            '$label,${editMinor(amount!, snapshot.currency)},${snapshot.currency},${monthKey(month)}',
        ].join('\r\n');
        final uri = await FilePicker.saveFile(
          fileName: 'finora-report-${monthKey(month)}.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
        );
        if (uri != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.tr('Report saved.', 'تم حفظ التقرير.')),
            ),
          );
        }
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tr(
                  userError(error),
                  'تعذّر حفظ التقرير. حاول مرة أخرى.',
                ),
              ),
            ),
          );
        }
      }
    }

    return PageBody(
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => setState(
                      () => month = DateTime(month.year, month.month - 1),
                    ),
                    tooltip: context.tr('Previous month', 'الشهر السابق'),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      DateFormat.yMMMM(context.finoraDateLocale).format(month),
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    onPressed: month == monthOnly(now)
                        ? null
                        : () => setState(
                            () => month = DateTime(month.year, month.month + 1),
                          ),
                    tooltip: context.tr('Next month', 'الشهر التالي'),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Center(
                child: Text(
                  context.tr(
                    'Combined in ${snapshot.currency}',
                    'الإجمالي بعملة ${snapshot.currency}',
                  ),
                ),
              ),
              for (final (label, arabic, amount) in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr(label, arabic)),
                  trailing: Text(
                    amount == null
                        ? '—'
                        : formatMinor(amount, snapshot.currency),
                  ),
                ),
              if (report.balanceIssue case final issue?)
                Text(
                  currencyIssueText(context, issue),
                  style: theme.textTheme.bodyMedium,
                ),
              if (report.activityIssue case final issue?)
                Text(
                  currencyIssueText(context, issue),
                  style: theme.textTheme.bodyMedium,
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.tonalIcon(
                  onPressed: balances == null || activity == null
                      ? null
                      : export,
                  icon: const Icon(Icons.download_outlined),
                  label: Text(
                    context.tr('Export report CSV', 'تصدير التقرير بصيغة CSV'),
                  ),
                ),
              ),
            ],
          ),
        ),
        SpendingCard(
          currency: snapshot.currency,
          categories: activity?.byCategory ?? const {},
          issue: report.activityIssue,
        ),
      ],
    );
  }
}
