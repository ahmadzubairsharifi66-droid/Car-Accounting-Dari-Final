class PartnerCurrencySummary {
  final double capital;
  final double withdrawals;
  final double profit;
  const PartnerCurrencySummary({
    required this.capital,
    required this.withdrawals,
    required this.profit,
  });
  double get balance => capital + profit - withdrawals;
  double get amountOwed => balance < 0 ? -balance : 0;
  double get amountAvailable => balance > 0 ? balance : 0;
}

/// Calculates one currency account only. Entries in another currency must
/// never be included in this calculation.
PartnerCurrencySummary calculatePartnerCurrencySummary({
  required List<Map<String, dynamic>> ledgerEntries,
}) {
  var capital = 0.0;
  var withdrawals = 0.0;
  var profit = 0.0;
  for (final entry in ledgerEntries) {
    final amount = double.tryParse('${entry['amount']}') ?? 0;
    switch (entry['kind']) {
      case 'سرمایه':
      case 'افزایش سرمایه':
        capital += amount;
        break;
      case 'کاهش سرمایه':
        capital -= amount;
        break;
      case 'برداشت':
        withdrawals += amount;
        break;
      case 'برگشت برداشت':
        withdrawals -= amount;
        break;
      case 'مفاد':
      case 'تعدیل مفاد':
        profit += amount;
        break;
      case 'کاهش مفاد':
        profit -= amount;
        break;
    }
  }
  return PartnerCurrencySummary(
    capital: capital,
    withdrawals: withdrawals,
    profit: profit,
  );
}

/// USD profit remains in USD. AFN profit remains in AFN.
/// PKR profit is converted using the exchange rate saved on that transaction.
({String currency, double amount}) allocatePartnerProfit({
  required String sourceCurrency,
  required double amount,
  required double rateToAFN,
}) {
  if (!amount.isFinite || amount < 0) {
    throw ArgumentError.value(amount, 'amount', 'Must be finite and non-negative');
  }
  switch (sourceCurrency.toUpperCase()) {
    case 'USD':
      return (currency: 'USD', amount: amount);
    case 'AFN':
      return (currency: 'AFN', amount: amount);
    case 'PKR':
      if (!rateToAFN.isFinite || rateToAFN <= 0) {
        throw ArgumentError.value(rateToAFN, 'rateToAFN', 'Must be positive and finite');
      }
      return (currency: 'AFN', amount: amount * rateToAFN);
    default:
      throw ArgumentError.value(sourceCurrency, 'sourceCurrency', 'Unsupported currency');
  }
}
