import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/partner_currency_accounting.dart';

void main() {
  test('keeps USD and AFN capital and withdrawals independent', () {
    final accounts = calculatePartnerCurrencyAccounts(
      ledgerEntries: [
        {'kind': 'سرمایه', 'amount': 1000, 'currency': 'USD'},
        {'kind': 'برداشت', 'amount': 100, 'currency': 'USD'},
        {'kind': 'سرمایه', 'amount': 70000, 'currency': 'AFN'},
        {'kind': 'برداشت', 'amount': 5000, 'currency': 'AFN'},
      ],
      profitAdjustments: {'USD': 50, 'AFN': 2500},
    );

    expect(accounts['USD']!.balance, 950);
    expect(accounts['AFN']!.balance, 67500);
    expect(accounts['USD']!.currency, 'USD');
    expect(accounts['AFN']!.currency, 'AFN');
  });

  test('treats legacy entries without currency as AFN only', () {
    final accounts = calculatePartnerCurrencyAccounts(
      ledgerEntries: [
        {'kind': 'سرمایه', 'amount': 12000},
      ],
    );

    expect(accounts['AFN']!.capital, 12000);
    expect(accounts['USD']!.capital, 0);
  });

  test('does not mix PKR or unsupported currencies into USD and AFN', () {
    final accounts = calculatePartnerCurrencyAccounts(
      ledgerEntries: [
        {'kind': 'سرمایه', 'amount': 50000, 'currency': 'PKR'},
        {'kind': 'سرمایه', 'amount': 300, 'currency': 'USD'},
      ],
    );

    expect(accounts['USD']!.capital, 300);
    expect(accounts['AFN']!.capital, 0);
  });

  test('calculates negative balance as amount owed in its own currency', () {
    final accounts = calculatePartnerCurrencyAccounts(
      ledgerEntries: [
        {'kind': 'سرمایه', 'amount': 100, 'currency': 'USD'},
        {'kind': 'برداشت', 'amount': 140, 'currency': 'USD'},
      ],
    );

    expect(accounts['USD']!.amountOwed, 40);
    expect(accounts['USD']!.amountAvailable, 0);
  });
}
