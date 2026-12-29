double calculateRealizedCarProfit({
  required Map<String, dynamic> car,
  required List<Map<String, dynamic>> deals,
  required List<Map<String, dynamic>> acquisitions,
}) {
  final carId = car['id'];
  final carDeals = deals.where((d) => d['carId'] == carId).toList()
    ..sort((a, b) {
      final byDate = (a['date'] ?? '').toString().compareTo((b['date'] ?? '').toString());
      return byDate != 0 ? byDate : ((a['id'] as int?) ?? 0).compareTo((b['id'] as int?) ?? 0);
    });
  final carAcquisitions = acquisitions.where((a) => a['carId'] == carId).toList()
    ..sort((a, b) {
      final byDate = (a['date'] ?? '').toString().compareTo((b['date'] ?? '').toString());
      return byDate != 0 ? byDate : ((a['id'] as int?) ?? 0).compareTo((b['id'] as int?) ?? 0);
    });
  var acquisitionIndex = 0;
  Map<String, dynamic>? activeAcquisition;
  var realized = 0.0;
  for (final deal in carDeals) {
    while (acquisitionIndex < carAcquisitions.length &&
        (carAcquisitions[acquisitionIndex]['date'] ?? '').toString().compareTo((deal['date'] ?? '').toString()) <= 0 &&
        ((carAcquisitions[acquisitionIndex]['date'] ?? '').toString() != '${deal['date'] ?? ''}' ||
            carAcquisitions[acquisitionIndex]['dealId'] == null ||
            ((carAcquisitions[acquisitionIndex]['dealId'] as int) <= ((deal['id'] as int?) ?? 0)))) {
      activeAcquisition = carAcquisitions[acquisitionIndex++];
    }
    final type = (deal['type'] ?? '').toString();
    if (type != 'فروش' && type != 'مالچه/تبدیلی') continue;
    final proceeds = (double.tryParse('${deal['amount']}') ?? 0) *
        (double.tryParse('${deal['rate']}') ?? 1);
    final cost = activeAcquisition == null
        ? (double.tryParse('${car['buy']}') ?? 0) * (double.tryParse('${car['buyRate']}') ?? 1)
        : (double.tryParse('${activeAcquisition['amountAFN']}') ??
            (double.tryParse('${activeAcquisition['amount']}') ?? 0) *
                (double.tryParse('${activeAcquisition['rate']}') ?? 1));
    final expenses =
        (double.tryParse('${deal['commission']}') ?? 0) * (double.tryParse('${deal['rate']}') ?? 1) +
        (double.tryParse('${deal['repair']}') ?? 0) * (double.tryParse('${deal['rate']}') ?? 1) +
        (double.tryParse('${deal['transport']}') ?? 0) * (double.tryParse('${deal['rate']}') ?? 1);
    realized += proceeds - cost - expenses;
    activeAcquisition = null;
  }
  return realized;
}
