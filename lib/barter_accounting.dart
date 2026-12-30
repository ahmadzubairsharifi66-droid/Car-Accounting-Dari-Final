class BarterSettlementSummary {
  final double differenceAFN;
  final String direction;
  final double settledAFN;
  final double remainingAFN;
  final double excessAFN;

  const BarterSettlementSummary({
    required this.differenceAFN,
    required this.direction,
    required this.settledAFN,
    required this.remainingAFN,
    required this.excessAFN,
  });

  bool get isSettled => remainingAFN <= 0.009;
}

String barterDirection(double differenceAFN) {
  if (differenceAFN > 0.009) return 'دریافت';
  if (differenceAFN < -0.009) return 'پرداخت';
  return 'بدون تفاوت';
}

BarterSettlementSummary calculateBarterSettlementSummary({
  required double outgoingAFN,
  required double incomingAFN,
  required List<Map<String, dynamic>> settlements,
}) {
  final difference = outgoingAFN - incomingAFN;
  final direction = barterDirection(difference);
  if (direction == 'بدون تفاوت') {
    return const BarterSettlementSummary(
      differenceAFN: 0,
      direction: 'بدون تفاوت',
      settledAFN: 0,
      remainingAFN: 0,
      excessAFN: 0,
    );
  }

  var settled = 0.0;
  for (final entry in settlements) {
    final amount = double.tryParse('${entry['amountAFN']}');
    if (amount == null || !amount.isFinite || amount <= 0) continue;
    if (entry['direction'] != direction) continue;
    settled += amount;
  }
  final due = difference.abs();
  final remaining = (due - settled).clamp(0.0, double.infinity).toDouble();
  final excess = (settled - due).clamp(0.0, double.infinity).toDouble();
  return BarterSettlementSummary(
    differenceAFN: difference,
    direction: direction,
    settledAFN: settled,
    remainingAFN: remaining,
    excessAFN: excess,
  );
}
