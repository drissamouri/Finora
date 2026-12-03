import 'package:finora/core/finora_data.dart';
import 'package:finora/core/planning.dart';
import 'package:finora/core/recurring_repository.dart';
import 'package:finora/core/repository.dart';

Future<void> seedDashboard(LedgerRepository repository, String theme) async {
  await repository.initialize(
    'MAD',
    theme,
    account: 'Checking',
    opening: 425000,
  );
  final cash = (await repository.read()).accounts.single.id;
  await repository.addAccount('Savings', 'MAD', AccountKind.savings, 840000);
  await repository.addAccount('Cash', 'MAD', AccountKind.cash, 106000);
  final today = DateTime.now();
  final schedules = RecurringRepository(repository);
  final nextMonth = DateTime(today.year, today.month + 1);
  for (final (id, title, kind, amount) in [
    ('salary', 'Salary', EntryKind.income, 1260000),
    ('expenses', 'Monthly expenses', EntryKind.expense, 714000),
  ]) {
    await schedules.save(
      ScheduledRule(
        id,
        title,
        cash,
        kind,
        amount,
        Schedule(nextMonth, Cadence.monthly),
      ),
    );
  }
  for (var month = -3; month <= 0; month++) {
    final date = DateTime(today.year, today.month + month, 1);
    for (final (category, title, kind, amount) in [
      ('Income', 'Salary', EntryKind.income, 1260000 + month.abs() * 87000),
      ('Housing', 'Rent', EntryKind.expense, 385000 + month.abs() * 32000),
      ('Groceries', 'Weekly groceries', EntryKind.expense, 148000),
      ('Transport', 'Transit pass', EntryKind.expense, 82400),
      ('Utilities', 'Electricity', EntryKind.expense, 98600),
    ]) {
      await repository.saveEntry(
        Entry(
          id: '$month-$category',
          accountId: cash,
          kind: kind,
          minor: amount,
          date: date,
          title: title,
          category: category,
        ),
      );
    }
  }
}
