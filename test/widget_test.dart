import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/accounting/malcha_accounting.dart';

void main() {
  test('AFN amount remains unchanged at rate one', () {
    expect(
      MalchaAccounting.toAfn(
        amount: 1250,
        currency: 'AFN',
        afnPerUnit: 1,
      ),
      1250,
    );
  });
}
