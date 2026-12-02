import 'dart:math' as math;

import 'finora_data.dart';

enum Cadence {
  daily('Daily', 1, 0),
  weekly('Weekly', 7, 0),
  fortnightly('Every two weeks', 14, 0),
  monthly('Monthly', 0, 1),
  quarterly('Quarterly', 0, 3),
  yearly('Yearly', 0, 12),
  custom('Custom days', 0, 0);

  const Cadence(this.label, this.days, this.months);
  final String label;
  final int days, months;
}

DateTime _utcDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

class Schedule {
  Schedule(this.start, this.cadence, {this.interval = 1, this.until}) {
    if (interval <= 0) {
      throw ArgumentError('Choose an interval of at least one day.');
    }
    if (until != null && dayOnly(until!).isBefore(dayOnly(start))) {
      throw ArgumentError('The end date must be on or after the start date.');
    }
  }
  final DateTime start;
  final DateTime? until;
  final Cadence cadence;
  final int interval;

  int get stepDays => cadence == Cadence.custom ? interval : cadence.days;

  DateTime _dateAt(int index) {
    if (stepDays > 0) {
      return DateTime(start.year, start.month, start.day + index * stepDays);
    }
    final offset = DateTime(start.year, start.month + index * cadence.months);
    final daysInMonth = DateTime(offset.year, offset.month + 1, 0).day;
    return DateTime(
      offset.year,
      offset.month,
      math.min(start.day, daysInMonth),
    );
  }

  Iterable<DateTime> between(DateTime from, DateTime through) sync* {
    final begin = dayOnly(from);
    final last = until == null || through.isBefore(until!)
        ? dayOnly(through)
        : dayOnly(until!);
    if (last.isBefore(begin)) return;
    final dayDiff = _utcDay(begin).difference(_utcDay(start)).inDays;
    final monthDiff =
        (begin.year - start.year) * 12 + begin.month - start.month;
    final offset = stepDays > 0
        ? dayDiff ~/ stepDays
        : monthDiff ~/ cadence.months;
    for (var index = math.max(0, offset); ; index++) {
      final date = _dateAt(index);
      if (date.isAfter(last)) break;
      if (!date.isBefore(begin)) yield date;
    }
  }

  ({int numerator, int denominator}) get annualMultiplier => stepDays > 0
      ? (numerator: 365, denominator: stepDays)
      : (numerator: 12, denominator: cadence.months);
}

int roundedRatio(int amount, int numerator, int denominator) {
  final product = BigInt.from(amount) * BigInt.from(numerator);
  final divisor = BigInt.from(denominator);
  final rounded = (product.abs() + divisor ~/ BigInt.two) ~/ divisor;
  return (product.isNegative ? -rounded : rounded).toInt();
}

class ForecastInput {
  const ForecastInput({
    required this.cash,
    required this.netWorth,
    required this.income,
    required this.expenses,
    required this.months,
    this.debt = 0,
    this.principal = 0,
    this.monthlyAllocation = 0,
    this.salaryGrowthBps = 0,
    this.inflationBps = 0,
    this.oneTime = 0,
    this.oneTimeMonth = 1,
  });
  final int cash,
      netWorth,
      income,
      expenses,
      months,
      debt,
      principal,
      monthlyAllocation,
      salaryGrowthBps,
      inflationBps,
      oneTime,
      oneTimeMonth;

  List<ForecastPoint> project() {
    var currentCash = cash;
    var currentWorth = netWorth;
    var currentDebt = debt;
    var currentIncome = income;
    var currentExpense = expenses;
    var allocated = 0;
    return [
      ForecastPoint(0, cash, netWorth, debt, 0, 0, 0),
      for (var month = 1; month <= months; month++)
        (() {
          if (month > 1) {
            currentIncome += roundedRatio(
              currentIncome,
              salaryGrowthBps,
              120000,
            );
            currentExpense += roundedRatio(
              currentExpense,
              inflationBps,
              120000,
            );
          }
          final movement = month == oneTimeMonth ? oneTime : 0;
          final paid = math.min(currentDebt, principal);
          final external = currentIncome - currentExpense + movement;
          currentCash += external - paid;
          currentWorth += external;
          currentDebt -= paid;
          allocated += monthlyAllocation;
          return ForecastPoint(
            month,
            currentCash,
            currentWorth,
            currentDebt,
            allocated,
            currentIncome + math.max(0, movement),
            currentExpense - math.min(0, movement),
          );
        })(),
    ];
  }
}

class ForecastPoint {
  const ForecastPoint(
    this.month,
    this.cash,
    this.netWorth,
    this.debt,
    this.allocated,
    this.income,
    this.expenses,
  );
  final int month, cash, netWorth, debt, allocated, income, expenses;
}
