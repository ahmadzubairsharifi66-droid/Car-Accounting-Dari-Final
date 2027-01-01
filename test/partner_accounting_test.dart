import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/partner_accounting.dart';

void main() {
  group('calculatePartnerAccountSummary', () {
    test('shows positive balance after capital and profit less withdrawals', () {
      final summary = calculatePartnerAccountSummary(
        ledgerEntries: [
          {'kind': 'سرمایه', 'amount': 10000},
          {'kind': 'افزایش سرمایه', 'amount': 2000},
          {'kind': 'برداشت', 'amount': 3000},
          {'kind': 'برگشت برداشت', 'amount': 500},
        ],
        profitAdjustment: 1500,
      );
      expect(summary.capital, 12000);
      expect(summary.withdrawals, 2500);
      expect(summary.balance, 11000);
      expect(summary.amountOwed, 0);
      expect(summary.amountAvailable, 11000);
    });

    test('reports amount owed when withdrawals exceed capital and profit', () {
      final summary = calculatePartnerAccountSummary(
        ledgerEntries: [
          {'kind': 'سرمایه', 'amount': 5000},
          {'kind': 'برداشت', 'amount': 7000},
        ],
        profitAdjustment: 500,
      );
      expect(summary.balance, -1500);
      expect(summary.amountOwed, 1500);
      expect(summary.amountAvailable, 0);
    });

    test('does not count manual profit as automatically calculated profit', () {
      final summary = calculatePartnerAccountSummary(
        ledgerEntries: [
          {'kind': 'سرمایه', 'amount': 1000},
          {'kind': 'برداشت', 'amount': 100},
        ],
        profitAdjustment: 250,
      );
      expect(summary.balance, 1150);
    });

    test('keeps USD and AFN ledger balances completely separate', () {
      final entries = [
        {'kind': 'سرمایه', 'amount': 1000, 'currency': 'AFN'},
        {'kind': 'برداشت', 'amount': 200, 'currency': 'AFN'},
        {'kind': 'سرمایه', 'amount': 300, 'currency': 'USD'},
        {'kind': 'برداشت', 'amount': 50, 'currency': 'USD'},
      ];
      final afn = calculatePartnerAccountSummary(
        ledgerEntries: entries,
        profitAdjustment: 100,
        currency: 'AFN',
      );
      final usd = calculatePartnerAccountSummary(
        ledgerEntries: entries,
        profitAdjustment: 100,
        currency: 'USD',
      );
      expect(afn.balance, 900);
      expect(usd.balance, 250);
      expect(usd.profit, 0);
    });

    test('treats pre-v13 ledger rows without currency as AFN', () {
      final summary = calculatePartnerAccountSummary(
        ledgerEntries: [
          {'kind': 'سرمایه', 'amount': 500},
          {'kind': 'سرمایه', 'amount': 20, 'currency': 'USD'},
        ],
        profitAdjustment: 0,
        currency: 'AFN',
      );
      expect(summary.capital, 500);
    });
  });
}
