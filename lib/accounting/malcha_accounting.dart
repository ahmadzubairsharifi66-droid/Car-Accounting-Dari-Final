/// Pure accounting rules for vehicle exchanges. All calculations use AFN.
class MalchaSettlement {
  const MalchaSettlement({
    required this.outgoingValueAfn,
    required this.incomingValueAfn,
    this.cashReceivedAfn = 0,
    this.cashPaidAfn = 0,
    this.receivableAfn = 0,
    this.payableAfn = 0,
  });
  final double outgoingValueAfn, incomingValueAfn;
  final double cashReceivedAfn, cashPaidAfn, receivableAfn, payableAfn;

  double get imbalanceAfn => outgoingValueAfn - incomingValueAfn
      - cashReceivedAfn + cashPaidAfn - receivableAfn + payableAfn;

  void validate({double toleranceAfn = 0.01}) {
    final values = [outgoingValueAfn, incomingValueAfn, cashReceivedAfn,
      cashPaidAfn, receivableAfn, payableAfn];
    if (values.any((v) => !v.isFinite || v < 0)) {
      throw ArgumentError('ارقام مالچه باید معتبر و غیرمنفی باشند.');
    }
    if (outgoingValueAfn <= 0 || incomingValueAfn <= 0) {
      throw ArgumentError('ارزش هر دو موتر باید بیشتر از صفر باشد.');
    }
    if (cashReceivedAfn > 0 && cashPaidAfn > 0) {
      throw ArgumentError('دریافت و پرداخت نقدی را هم‌زمان مثبت ثبت نکنید.');
    }
    if (receivableAfn > 0 && payableAfn > 0) {
      throw ArgumentError('طلب و بدهی هم‌زمان برای یک طرف معامله مجاز نیست.');
    }
    if (imbalanceAfn.abs() > toleranceAfn) {
      throw ArgumentError('تسویه مالچه توازن ندارد؛ اختلاف ' +
        imbalanceAfn.toStringAsFixed(2) + ' افغانی است.');
    }
  }
}

class MalchaAccounting {
  static double toAfn({required double amount, required String currency,
    required double afnPerUnit}) {
    if (!amount.isFinite || amount < 0 ||
        !afnPerUnit.isFinite || afnPerUnit <= 0) {
      throw ArgumentError('مبلغ و نرخ ارز معتبر نیست.');
    }
    if (!const {'AFN', 'USD', 'PKR'}.contains(currency)) {
      throw ArgumentError('واحد پول پشتیبانی نمی‌شود.');
    }
    if (currency == 'AFN' && (afnPerUnit - 1).abs() > 0.000001) {
      throw ArgumentError('نرخ افغانی باید ۱ باشد.');
    }
    return amount * (currency == 'AFN' ? 1 : afnPerUnit);
  }

  static double disposalProfitAfn({required double outgoingFairValueAfn,
    required double carryingCostAfn, required double disposalExpensesAfn}) {
    _nonNegative(outgoingFairValueAfn, 'ارزش موتر واگذار شده');
    _nonNegative(carryingCostAfn, 'بهای تمام شده');
    _nonNegative(disposalExpensesAfn, 'مصارف واگذاری');
    return outgoingFairValueAfn - carryingCostAfn - disposalExpensesAfn;
  }

  static double incomingOpeningCostAfn({required double incomingFairValueAfn,
    required double directAcquisitionExpensesAfn}) {
    _nonNegative(incomingFairValueAfn, 'ارزش موتر دریافت شده');
    _nonNegative(directAcquisitionExpensesAfn, 'مصارف مستقیم دریافت');
    return incomingFairValueAfn + directAcquisitionExpensesAfn;
  }

  static void _nonNegative(double value, String label) {
    if (!value.isFinite || value < 0) {
      throw ArgumentError(label + ' باید عدد معتبر و غیرمنفی باشد.');
    }
  }
}
