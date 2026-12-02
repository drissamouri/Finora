import 'exchange_rates.dart';
import 'finora_data.dart';

class CurrencyReport {
  const CurrencyReport({
    required this.balances,
    required this.activity,
    required this.balanceIssue,
    required this.activityIssue,
  });

  final CurrencyBalances? balances;
  final CurrencyActivity? activity;
  final String? balanceIssue, activityIssue;
}

class CurrencyBalances {
  const CurrencyBalances(
    this.cash,
    this.savings,
    this.assets,
    this.liabilities,
  );

  final int cash, savings, assets, liabilities;
  int get netWorth => assets - liabilities;
}

class CurrencyActivity {
  const CurrencyActivity(
    this.income,
    this.expenses,
    this.byCategory,
    this.byDescription,
  );

  final int income, expenses;
  final Map<String, int> byCategory, byDescription;
  int get cashFlow => income - expenses;
  double? get savingsRate => income == 0 ? null : cashFlow / income;
}

/// Stocks are valued on the closing date, and flows on each posting date.
CurrencyReport calculateCurrencyReport(
  Iterable<LedgerAccount> accounts,
  Iterable<Entry> entries, {
  required String currency,
  required ExchangeRates rates,
  required DateTime start,
  required DateTime through,
  Iterable<LedgerAccount>? balanceAccounts,
}) {
  final (balances, balanceIssue) = currencyBalances(
    balanceAccounts ?? accounts,
    entries,
    currency: currency,
    rates: rates,
    through: through,
  );
  final (activity, activityIssue) = currencyActivity(
    accounts,
    entries,
    currency: currency,
    rates: rates,
    start: start,
    through: through,
  );
  return CurrencyReport(
    balances: balances,
    activity: activity,
    balanceIssue: balanceIssue,
    activityIssue: activityIssue,
  );
}

(CurrencyBalances?, String?) currencyBalances(
  Iterable<LedgerAccount> accounts,
  Iterable<Entry> entries, {
  required String currency,
  required ExchangeRates rates,
  required DateTime through,
}) {
  final nativeBalances = accountBalances(accounts, entries, through);
  final missing = <String, DateTime>{};
  var cash = BigInt.zero;
  var savings = BigInt.zero;
  var assets = BigInt.zero;
  var liabilities = BigInt.zero;
  for (final account in accounts) {
    final value = rates.convert(
      nativeBalances[account.id]!,
      account.currency,
      currency,
      through,
    );
    if (value == null) {
      missing[account.currency] = through;
      continue;
    }
    if (account.kind.isCash) cash += value;
    if (account.kind == AccountKind.savings) savings += value;
    if (value.isNegative) {
      liabilities -= value;
    } else {
      assets += value;
    }
  }
  if (missing.isNotEmpty) return (null, _missingRates(missing, currency));
  if (!_fits([cash, savings, assets, liabilities])) return (null, _tooLarge);
  return (
    CurrencyBalances(
      cash.toInt(),
      savings.toInt(),
      assets.toInt(),
      liabilities.toInt(),
    ),
    null,
  );
}

(CurrencyActivity?, String?) currencyActivity(
  Iterable<LedgerAccount> accounts,
  Iterable<Entry> entries, {
  required String currency,
  required ExchangeRates rates,
  required DateTime start,
  required DateTime through,
}) {
  final currencies = {
    for (final account in accounts) account.id: account.currency,
  };
  final first = dayOnly(start);
  final last = dayOnly(through);
  final missing = <String, DateTime>{};
  final categories = <String, BigInt>{};
  final descriptions = <String, BigInt>{};
  var income = BigInt.zero;
  var expenses = BigInt.zero;
  for (final entry in entries) {
    final day = dayOnly(entry.date);
    if (day.isBefore(first) || day.isAfter(last)) continue;
    if (entry.kind != EntryKind.income && !entry.kind.affectsSpending) continue;
    final from = currencies[entry.accountId];
    if (from == null) continue;
    final exchange = rates.exchange(from, currency, day);
    if (exchange == null) {
      final earliest = missing[from];
      if (earliest == null || day.isBefore(earliest)) missing[from] = day;
      continue;
    }
    final amount = exchange.convert(BigInt.from(entry.minor));
    if (entry.kind == EntryKind.income) {
      income += amount;
      continue;
    }
    final isRefund = entry.kind == EntryKind.refund;
    final signed = isRefund ? -amount : amount;
    expenses += signed;
    _add(descriptions, entry.title, signed);
    if (entry.splits.isEmpty) {
      _add(categories, entry.category ?? 'Uncategorized', signed);
      continue;
    }
    final parts = exchange.allocate([
      for (final split in entry.splits) split.minor,
    ], amount);
    for (final (index, split) in entry.splits.indexed) {
      _add(categories, split.category, isRefund ? -parts[index] : parts[index]);
    }
  }
  if (missing.isNotEmpty) return (null, _missingRates(missing, currency));
  final spending = categories.values
      .where((amount) => amount > BigInt.zero)
      .fold(BigInt.zero, (sum, amount) => sum + amount);
  if (!_fits([
    income,
    expenses,
    income - expenses,
    spending,
    ...categories.values,
    ...descriptions.values,
  ])) {
    return (null, _tooLarge);
  }
  return (
    CurrencyActivity(
      income.toInt(),
      expenses.toInt(),
      Map.unmodifiable(
        categories.map((key, value) => MapEntry(key, value.toInt())),
      ),
      Map.unmodifiable(
        descriptions.map((key, value) => MapEntry(key, value.toInt())),
      ),
    ),
    null,
  );
}

void _add(Map<String, BigInt> amounts, String key, BigInt value) =>
    amounts.update(key, (total) => total + value, ifAbsent: () => value);

// Keep values safely representable in both currency formatting and charts.
final _maxReportMinor = BigInt.from(9007199254740991);
bool _fits(Iterable<BigInt> values) =>
    values.every((value) => value.abs() <= _maxReportMinor);
const _tooLarge = 'A converted total is too large to display.';

String _missingRates(Map<String, DateTime> missing, String currency) {
  final pairs = [
    for (final from in missing.keys.toList()..sort())
      '$from/$currency on or before ${dateKey(missing[from]!)}',
  ];
  return 'Add exchange rates in Settings for ${pairs.join(', ')}.';
}
