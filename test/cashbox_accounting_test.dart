import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/cashbox_accounting.dart';

void main() {
  group('calculateCashboxBalance', () {
    test('keeps AFN, USD and PKR balances separate', () {
      final entries = [
        {'currency': 'AFN', 'amount': 1200, 'direction': 'دریافت'},
        {'currency': 'AFN', 'amount': 300, 'direction': 'پرداخت'},
        {'currency': 'USD', 'amount': 100, 'direction': 'دریافت'},
        {'currency': 'PKR', 'amount': 5000, 'direction': 'پرداخت'},
      ];
      final afn = calculateCashboxBalance(currency: 'AFN', opening: 50, entries: entries);
      final usd = calculateCashboxBalance(currency: 'USD', opening: 10, entries: entries);
      final pkr = calculateCashboxBalance(currency: 'PKR', opening: 0, entries: entries);
      expect(afn.balance, 950);
      expect(usd.balance, 110);
      expect(pkr.balance, -5000);
    });

    test('ignores malformed, zero and negative ledger amounts', () {
      final result = calculateCashboxBalance(
        currency: 'AFN',
        opening: 25,
        entries: [
          {'currency': 'AFN', 'amount': 'bad', 'direction': 'دریافت'},
          {'currency': 'AFN', 'amount': 0, 'direction': 'دریافت'},
          {'currency': 'AFN', 'amount': -10, 'direction': 'پرداخت'},
          {'currency': 'AFN', 'amount': 15, 'direction': 'پرداخت'},
        ],
      );
      expect(result.income, 0);
      expect(result.expense, 15);
      expect(result.balance, 10);
    });

    test('rejects unsupported currency instead of silently mixing it', () {
      expect(
        () => calculateCashboxBalance(currency: 'EUR', opening: 0, entries: const []),
        throwsArgumentError,
      );
    });
  });
}
