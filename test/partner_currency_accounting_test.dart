import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/partner_currency_accounting.dart';

void main() {
  group('partner currency-separated accounts', () {
    test('calculates a currency ledger without mixing other currencies', () {
      final usd = calculatePartnerCurrencySummary(ledgerEntries: [
        {'kind': 'سرمایه', 'amount': 1000},
        {'kind': 'برداشت', 'amount': 200},
        {'kind': 'مفاد', 'amount': 50},
      ]);
      expect(usd.capital, 1000);
      expect(usd.withdrawals, 200);
      expect(usd.profit, 50);
      expect(usd.balance, 850);
    });

    test('reports partner debt when withdrawals exceed that currency balance', () {
      final afn = calculatePartnerCurrencySummary(ledgerEntries: [
        {'kind': 'سرمایه', 'amount': 500},
        {'kind': 'برداشت', 'amount': 700},
      ]);
      expect(afn.amountOwed, 200);
      expect(afn.amountAvailable, 0);
    });

    test('keeps USD profit in USD', () {
      final result = allocatePartnerProfit(
        sourceCurrency: 'USD', amount: 125, rateToAFN: 70,
      );
      expect(result.currency, 'USD');
      expect(result.amount, 125);
    });

    test('keeps AFN profit in AFN', () {
      final result = allocatePartnerProfit(
        sourceCurrency: 'AFN', amount: 2500, rateToAFN: 1,
      );
      expect(result.currency, 'AFN');
      expect(result.amount, 2500);
    });

    test('converts PKR profit to AFN using the saved transaction rate', () {
      final result = allocatePartnerProfit(
        sourceCurrency: 'PKR', amount: 10000, rateToAFN: 0.25,
      );
      expect(result.currency, 'AFN');
      expect(result.amount, 2500);
    });

    test('rejects invalid PKR exchange rates', () {
      expect(
        () => allocatePartnerProfit(
          sourceCurrency: 'PKR', amount: 100, rateToAFN: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
