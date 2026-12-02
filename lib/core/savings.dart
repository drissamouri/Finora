import 'dart:math' as math;

import 'finora_data.dart';
import 'planning.dart';

class SavingsPoint {
  const SavingsPoint(this.date, this.balance);
  final DateTime date;
  final int balance;
}

List<SavingsPoint> projectSavings({
  required DateTime from,
  required int initial,
  required int target,
  required int contribution,
  required int annualRateBps,
  required Cadence cadence,
}) {
  final start = dayOnly(from);
  final points = [SavingsPoint(start, initial)];
  if (initial >= target) return points;
  if (cadence != Cadence.monthly &&
      cadence != Cadence.weekly &&
      cadence != Cadence.fortnightly) {
    throw ArgumentError(
      'Choose weekly, fortnightly, or monthly contributions.',
    );
  }
  final schedule = Schedule(start, cadence);
  final until = DateTime(start.year + 50, start.month, start.day);
  final multiplier = schedule.annualMultiplier;
  var balance = initial;
  for (final date in schedule.between(
    DateTime(start.year, start.month, start.day + 1),
    until,
  )) {
    final interest = roundedRatio(
      balance,
      annualRateBps * multiplier.denominator,
      10000 * multiplier.numerator,
    );
    final next = balance + contribution + interest;
    if (next == balance) break;
    balance = math.max(0, next);
    points.add(SavingsPoint(date, balance));
    if (balance >= target) break;
  }
  return points;
}
