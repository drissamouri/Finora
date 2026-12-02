import 'finora_data.dart' show dateKey, dayOnly;
import 'money.dart';

/// A user-entered number of quote currency units per base currency unit.
class ExchangeRate {
  factory ExchangeRate(
    String base,
    String quote,
    DateTime effectiveOn,
    String input,
  ) {
    if (base == quote ||
        !currencyDigits.containsKey(base) ||
        !currencyDigits.containsKey(quote)) {
      throw const FormatException('Choose two different supported currencies.');
    }
    if (effectiveOn.year < 1900 || effectiveOn.year > 9999) {
      throw const FormatException('Choose a date in 1900 or later.');
    }
    final match = RegExp(r'^(\d{1,12})(?:[.,](\d{1,12}))?$')
        .firstMatch(input.trim());
    final fraction = match?[2] ?? '';
    final numerator = match == null
        ? BigInt.zero
        : BigInt.parse('${match[1]}$fraction');
    if (numerator <= BigInt.zero) {
      throw const FormatException(
        'Enter a positive rate with up to 12 digits on each side of the decimal.',
      );
    }
    return ExchangeRate._(
      base,
      quote,
      dayOnly(effectiveOn),
      input.trim().replaceAll(',', '.'),
      numerator,
      BigInt.from(10).pow(fraction.length),
    );
  }

  ExchangeRate._(
    this.base,
    this.quote,
    this.effectiveOn,
    this.rate,
    this._numerator,
    this._denominator,
  );

  final String base, quote, rate;
  final DateTime effectiveOn;
  final BigInt _numerator, _denominator;
  (String, String) get _pair => _currencyPair(base, quote);
  String get id => '${_pair.$1}/${_pair.$2}/${dateKey(effectiveOn)}';
  String get description => '1 $base = $rate $quote';

  MinorExchange _exchange(String from, String to) {
    final reversed = from == quote;
    final scale = BigInt.from(10);
    return MinorExchange._(
      (reversed ? _denominator : _numerator) * scale.pow(currencyDigits[to]!),
      (reversed ? _numerator : _denominator) * scale.pow(currencyDigits[from]!),
    );
  }
}

(String, String) _currencyPair(String from, String to) =>
    from.compareTo(to) < 0 ? (from, to) : (to, from);

class ExchangeRates {
  ExchangeRates(Iterable<ExchangeRate> rates) {
    for (final rate in rates) {
      (_rates[rate._pair] ??= []).add(rate);
    }
    for (final history in _rates.values) {
      history.sort((a, b) => b.effectiveOn.compareTo(a.effectiveOn));
    }
  }

  final _rates = <(String, String), List<ExchangeRate>>{};

  MinorExchange? exchange(String from, String to, DateTime on) {
    if (from == to) return MinorExchange._(BigInt.one, BigInt.one);
    final date = dayOnly(on);
    final rate = _rates[_currencyPair(from, to)]
        ?.where((rate) => !rate.effectiveOn.isAfter(date))
        .firstOrNull;
    return rate?._exchange(from, to);
  }

  BigInt? convert(BigInt amount, String from, String to, DateTime on) =>
      amount == BigInt.zero ? amount : exchange(from, to, on)?.convert(amount);
}

class MinorExchange {
  const MinorExchange._(this._numerator, this._denominator);
  final BigInt _numerator, _denominator;

  BigInt convert(BigInt amount) {
    final scaled = amount.abs() * _numerator;
    final whole = scaled ~/ _denominator;
    final roundUp = (scaled % _denominator) * BigInt.two >= _denominator;
    final rounded = roundUp ? whole + BigInt.one : whole;
    return amount.isNegative ? -rounded : rounded;
  }

  /// Allocate minor-unit remainders so converted categories sum to the
  /// rounded transaction amount. Original split order breaks ties.
  List<BigInt> allocate(List<int> amounts, BigInt roundedTotal) {
    final scaled = [
      for (final amount in amounts) BigInt.from(amount) * _numerator,
    ];
    final result = [for (final value in scaled) value ~/ _denominator];
    final remainder =
        roundedTotal - result.fold(BigInt.zero, (sum, value) => sum + value);
    if (remainder == BigInt.zero) return result;
    final order = List.generate(scaled.length, (index) => index)
      ..sort((a, b) {
        final compare = (scaled[b] % _denominator).compareTo(
          scaled[a] % _denominator,
        );
        return compare == 0 ? a.compareTo(b) : compare;
      });
    for (final index in order.take(remainder.toInt())) {
      result[index] += BigInt.one;
    }
    return result;
  }
}
