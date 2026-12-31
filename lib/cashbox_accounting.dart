/// Pure cashbox ledger calculations. All amounts are stored in their
/// original currency; no implicit currency conversion is performed.
const supportedCashCurrencies = <String>{'AFN', 'USD', 'PKR'};

class CashboxBalance {
  const CashboxBalance({
    required this.currency,
    required this.opening,
    required this.income,
    required this.expense,
  });

  final String currency;
  final double opening;
  final double income;
  final double expense;

  double get balance => opening + income - expense;
}

/// Calculates one currency balance from ledger rows. Rows in other currencies
/// are deliberately ignored so AFN, USD and PKR never mix.
CashboxBalance calculateCashboxBalance({
  required String currency,
  required double opening,
  required Iterable<Map<String, dynamic>> entries,
}) {
  if (!supportedCashCurrencies.contains(currency)) {
    throw ArgumentError.value(currency, 'currency', 'Unsupported cash currency');
  }
  var income = 0.0;
  var expense = 0.0;
  for (final entry in entries) {
    if (entry['currency'] != currency) continue;
    final amount = _cashAmount(entry['amount']);
    if (amount <= 0) continue;
    switch (entry['direction']) {
      case 'دریافت':
        income += amount;
        break;
      case 'پرداخت':
        expense += amount;
        break;
    }
  }
  return CashboxBalance(
    currency: currency,
    opening: opening,
    income: income,
    expense: expense,
  );
}

double _cashAmount(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0;
}
