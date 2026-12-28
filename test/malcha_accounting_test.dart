import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/accounting/malcha_accounting.dart';
void main() {
  group('MalchaSettlement', () {
    test('balances with cash received', () {
      const s = MalchaSettlement(outgoingValueAfn: 300000,
        incomingValueAfn: 250000, cashReceivedAfn: 50000);
      expect(s.imbalanceAfn, 0);
      expect(() => s.validate(), returnsNormally);
    });
    test('balances with cash paid', () {
      const s = MalchaSettlement(outgoingValueAfn: 250000,
        incomingValueAfn: 300000, cashPaidAfn: 50000);
      expect(() => s.validate(), returnsNormally);
    });
    test('balances with receivable', () {
      const s = MalchaSettlement(outgoingValueAfn: 300000,
        incomingValueAfn: 250000, receivableAfn: 50000);
      expect(() => s.validate(), returnsNormally);
    });
    test('balances with payable', () {
      const s = MalchaSettlement(outgoingValueAfn: 250000,
        incomingValueAfn: 300000, payableAfn: 50000);
      expect(() => s.validate(), returnsNormally);
    });
    test('rejects unbalanced settlement', () {
      const s = MalchaSettlement(outgoingValueAfn: 300000,
        incomingValueAfn: 250000, cashReceivedAfn: 40000);
      expect(() => s.validate(), throwsArgumentError);
    });
    test('rejects both receivable and payable', () {
      const s = MalchaSettlement(outgoingValueAfn: 300000,
        incomingValueAfn: 250000, receivableAfn: 30000, payableAfn: 20000);
      expect(() => s.validate(), throwsArgumentError);
    });
  });
  group('currency and cost basis', () {
    test('converts USD at transaction rate', () {
      expect(MalchaAccounting.toAfn(amount: 2000, currency: 'USD',
        afnPerUnit: 70), 140000);
    });
    test('AFN uses rate one', () {
      expect(MalchaAccounting.toAfn(amount: 2000, currency: 'AFN',
        afnPerUnit: 1), 2000);
    });
    test('calculates disposal profit', () {
      expect(MalchaAccounting.disposalProfitAfn(
        outgoingFairValueAfn: 300000, carryingCostAfn: 270000,
        disposalExpensesAfn: 5000), 25000);
    });
    test('calculates incoming opening cost once', () {
      expect(MalchaAccounting.incomingOpeningCostAfn(
        incomingFairValueAfn: 250000,
        directAcquisitionExpensesAfn: 3000), 253000);
    });
  });
}