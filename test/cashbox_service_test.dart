import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/cashbox_service.dart';

void main() {
  test('cash balances are independent by currency', () {
    final rows = <Map<String, Object?>>[
      {'direction':'دخل','amount':1000.0,'currency':'AFN'},
      {'direction':'خرج','amount':250.0,'currency':'AFN'},
      {'direction':'دخل','amount':100.0,'currency':'USD'},
      {'direction':'خرج','amount':20.0,'currency':'PKR'},
    ];
    expect(cashBalance(rows, 'AFN'), 750);
    expect(cashBalance(rows, 'USD'), 100);
    expect(cashBalance(rows, 'PKR'), -20);
  });

  test('zero and unrelated currencies do not change balance', () {
    final rows = <Map<String, Object?>>[
      {'direction':'دخل','amount':0.0,'currency':'AFN'},
      {'direction':'دخل','amount':10.0,'currency':'USD'},
    ];
    expect(cashBalance(rows, 'AFN'), 0);
  });
}
