import 'package:intl/intl.dart';

const currencyDigits = {
  'MAD': 2,
  'USD': 2,
  'EUR': 2,
  'GBP': 2,
  'CAD': 2,
  'CHF': 2,
  'AUD': 2,
  'AED': 2,
  'SAR': 2,
  'JPY': 0,
  'KRW': 0,
  'KWD': 3,
  'BHD': 3,
  'TND': 3,
  'CNY': 2,
  'INR': 2,
};

const maxMinor = 9999999999999;

bool validMinor(int value) => value >= -maxMinor && value <= maxMinor;

String normalizeDigits(String input) => String.fromCharCodes(
  input.runes.map(
    (rune) => switch (rune) {
      >= 0x0660 && <= 0x0669 => rune - 0x0660 + 0x30,
      >= 0x06F0 && <= 0x06F9 => rune - 0x06F0 + 0x30,
      _ => rune,
    },
  ),
);

int parseMinor(String input, String currency) {
  final digits = currencyDigits[currency];
  if (digits == null) throw const FormatException('Unsupported currency.');
  final text = normalizeDigits(input)
      .trim()
      .replaceAll(RegExp(r'[ \u00a0\u202f]'), '')
      .replaceAll('٫', '.')
      .replaceAll('−', '-')
      .replaceAllMapped(RegExp(r'(?<=\d)٬(?=\d{3}(?:٬|[.,]|$))'), (_) => '');
  final match = RegExp(r'^([+-]?)(\d+)(?:[.,](\d+))?$').firstMatch(text);
  if (match == null) throw const FormatException('Enter a valid amount.');
  final fraction = match[3] ?? '';
  if (fraction.length > digits) {
    throw FormatException('Use at most $digits decimal places for $currency.');
  }
  final magnitude = BigInt.parse(
    '${match[2]}${fraction.padRight(digits, '0')}',
  );
  if (magnitude > BigInt.from(maxMinor)) {
    throw const FormatException('Amount is too large.');
  }
  return magnitude.toInt() * (match[1] == '-' ? -1 : 1);
}

String formatMinor(int amount, String currency) {
  final digits = currencyDigits[currency] ?? 2;
  final absolute = amount.abs().toString().padLeft(digits + 1, '0');
  final point = absolute.length - digits;
  final whole = NumberFormat.decimalPattern('en')
      .format(int.parse(absolute.substring(0, point)));
  final fraction = digits == 0 ? '' : '.${absolute.substring(point)}';
  final sign = amount < 0 ? '−' : '';
  final symbol = switch (currency) {
    'USD' => r'$',
    'EUR' => '€',
    'GBP' => '£',
    'JPY' => '¥',
    _ => null,
  };
  return symbol == null
      ? '$sign$whole$fraction $currency'
      : '$sign$symbol$whole$fraction';
}

String editMinor(int amount, String currency) {
  final digits = currencyDigits[currency] ?? 2;
  final absolute = amount.abs().toString().padLeft(digits + 1, '0');
  final point = absolute.length - digits;
  return '${amount < 0 ? '-' : ''}${absolute.substring(0, point)}'
      '${digits == 0 ? '' : '.${absolute.substring(point)}'}';
}
