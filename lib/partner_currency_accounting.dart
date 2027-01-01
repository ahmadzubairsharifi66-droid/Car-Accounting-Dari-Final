/// Currency-aware partner account summaries.
///
/// Legacy ledger rows without a currency are treated as AFN. PKR rows are
/// deliberately not converted here: callers must convert them using the
/// exchange rate stored on the originating transaction and post the result
/// to AFN, so historical rates are never guessed.
const partnerAccountCurrencies = <String>['USD', 'AFN'];

class PartnerCurrencySummary {
  final String currency;
  final double capital;
  final double withdrawals;
  final double profit;

  const PartnerCurrencySummary({
    required this.currency,
    required this.capital,
    required this.withdrawals,
    required this.profit,
  });

  double get balance => capital + profit - withdrawals;
  double get amountOwed => balance < 0 ? -balance : 0;
  double get amountAvailable => balance > 0 ? balance : 0;
}

Map<String, PartnerCurrencySummary> calculatePartnerCurrencyAccounts({
  required Iterable<Map<String, dynamic>> ledgerEntries,
  Map<String, double> profitAdjustments = const <String, double>{},
}) {
  final totals = <String, Map<String, double>>{
    for (final currency in partnerAccountCurrencies)
      currency: <String, double>{
        'capital': 0,
        'withdrawals': 0,
      },
  };

  for (final entry in ledgerEntries) {
    final currency = (entry['currency'] ?? 'AFN').toString().toUpperCase();
    final bucket = totals[currency];
    if (bucket == null) continue;

    final amount = double.tryParse('${entry['amount']}');
    if (amount == null || !amount.isFinite) continue;

    switch (entry['kind']) {
      case 'سرمایه':
      case 'افزایش سرمایه':
        bucket['capital'] = bucket['capital']! + amount;
        break;
      case 'کاهش سرمایه':
        bucket['capital'] = bucket['capital']! - amount;
        break;
      case 'برداشت':
        bucket['withdrawals'] = bucket['withdrawals']! + amount;
        break;
      case 'برگشت برداشت':
        bucket['withdrawals'] = bucket['withdrawals']! - amount;
        break;
    }
  }

  return <String, PartnerCurrencySummary>{
    for (final currency in partnerAccountCurrencies)
      currency: PartnerCurrencySummary(
        currency: currency,
        capital: totals[currency]!['capital']!,
        withdrawals: totals[currency]!['withdrawals']!,
        profit: profitAdjustments[currency] ?? 0,
      ),
  };
}
