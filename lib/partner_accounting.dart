class PartnerAccountSummary {
  final double capital;
  final double withdrawals;
  final double profit;
  const PartnerAccountSummary({
    required this.capital,
    required this.withdrawals,
    required this.profit,
  });
  double get balance => capital + profit - withdrawals;
  double get amountOwed => balance < 0 ? -balance : 0;
  double get amountAvailable => balance > 0 ? balance : 0;
}

PartnerAccountSummary calculatePartnerAccountSummary({
  required List<Map<String, dynamic>> ledgerEntries,
  required double profitAdjustment,
  String currency = 'AFN',
}) {
  var capital = 0.0;
  var withdrawals = 0.0;
  for (final entry in ledgerEntries) {
    // Rows created before schema v13 are treated as legacy AFN entries.
    final entryCurrency = entry['currency'] ?? 'AFN';
    if (entryCurrency != currency) continue;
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
    }
  }
  return PartnerAccountSummary(
    capital: capital,
    withdrawals: withdrawals,
    // The legacy partner-level profit field is denominated in AFN.
    profit: currency == 'AFN' ? profitAdjustment : 0,
  );
}
