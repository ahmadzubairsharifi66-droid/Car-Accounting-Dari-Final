import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/accounting_math.dart';

void main() {
  group('calculateRealizedCarProfit', () {
    test('uses the incoming barter value as the next car cost basis', () {
      final firstCar = calculateRealizedCarProfit(
        car: {'id': 1, 'buy': 1000, 'buyRate': 1},
        deals: [
          {'id': 10, 'carId': 1, 'type': 'مالچه/تبدیلی', 'date': '2026-12-01', 'amount': 1200, 'rate': 1},
        ],
        acquisitions: [
          {'id': 1, 'carId': 1, 'dealId': null, 'date': '2026-11-01', 'amountAFN': 1000},
        ],
      );
      final secondCar = calculateRealizedCarProfit(
        car: {'id': 2, 'buy': 900, 'buyRate': 1},
        deals: [
          {'id': 11, 'carId': 2, 'type': 'فروش', 'date': '2026-12-10', 'amount': 1000, 'rate': 1},
        ],
        acquisitions: [
          {'id': 2, 'carId': 2, 'dealId': 10, 'date': '2026-12-01', 'amountAFN': 900},
        ],
      );
      expect(firstCar, 200);
      expect(secondCar, 100);
    });

    test('deducts commission, repair and transport in transaction currency rate', () {
      final profit = calculateRealizedCarProfit(
        car: {'id': 3, 'buy': 1000, 'buyRate': 1},
        deals: [
          {'id': 12, 'carId': 3, 'type': 'فروش', 'date': '2026-12-02',
           'amount': 1500, 'rate': 2, 'commission': 10, 'repair': 5, 'transport': 5},
        ],
        acquisitions: [
          {'id': 3, 'carId': 3, 'date': '2026-11-01', 'amountAFN': 1000},
        ],
      );
      expect(profit, 1960);
    });

    test('counts same-day barter profit and applies the received car cost to a later sale', () {
      final profit = calculateRealizedCarProfit(
        car: {'id': 4, 'buy': 700, 'buyRate': 1},
        deals: [
          {'id': 20, 'carId': 4, 'type': 'مالچه/تبدیلی', 'date': '2026-12-20', 'amount': 800, 'rate': 1},
          {'id': 21, 'carId': 4, 'type': 'فروش', 'date': '2026-12-20', 'amount': 900, 'rate': 1},
        ],
        acquisitions: [
          {'id': 4, 'carId': 4, 'dealId': null, 'date': '2026-11-01', 'amountAFN': 700},
          {'id': 5, 'carId': 4, 'dealId': 20, 'date': '2026-12-20', 'amountAFN': 800},
        ],
      );
      // 100 profit on the barter, then 100 on selling the received car.
      expect(profit, 200);
    });
  });
}
