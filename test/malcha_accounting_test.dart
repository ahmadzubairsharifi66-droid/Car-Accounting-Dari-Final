import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/main.dart';

void main() {
  group('MalchaAccounting', () {
    test('balances equal-value exchange without cash', () {
      expect(
        MalchaAccounting.balanceDifference(
          outgoingValueAfn: 200000,
          incomingValueAfn: 200000,
          cashNetAfn: 0,
          receivableAfn: 0,
        ),
        0,
      );
      expect(
        () => MalchaAccounting.validate(
          outgoingCarId: 1,
          incomingCarId: 2,
          outgoingValueAfn: 200000,
          incomingValueAfn: 200000,
          cashNetAfn: 0,
          receivableAfn: 0,
        ),
        returnsNormally,
      );
    });

    test('balances when cash is received by the outgoing-car side', () {
      expect(
        () => MalchaAccounting.validate(
          outgoingCarId: 1,
          incomingCarId: 2,
          outgoingValueAfn: 200000,
          incomingValueAfn: 180000,
          cashNetAfn: 20000,
          receivableAfn: 0,
        ),
        returnsNormally,
      );
    });

    test('balances when cash is paid by the outgoing-car side', () {
      expect(
        () => MalchaAccounting.validate(
          outgoingCarId: 1,
          incomingCarId: 2,
          outgoingValueAfn: 180000,
          incomingValueAfn: 200000,
          cashNetAfn: -20000,
          receivableAfn: 0,
        ),
        returnsNormally,
      );
    });

    test('rejects an unbalanced exchange', () {
      expect(
        () => MalchaAccounting.validate(
          outgoingCarId: 1,
          incomingCarId: 2,
          outgoingValueAfn: 200000,
          incomingValueAfn: 180000,
          cashNetAfn: 10000,
          receivableAfn: 0,
        ),
        throwsArgumentError,
      );
    });

    test('rejects using the same car on both sides', () {
      expect(
        () => MalchaAccounting.validate(
          outgoingCarId: 7,
          incomingCarId: 7,
          outgoingValueAfn: 200000,
          incomingValueAfn: 180000,
          cashNetAfn: 20000,
          receivableAfn: 0,
        ),
        throwsArgumentError,
      );
    });

    test('calculates disposal result after direct disposal expenses', () {
      expect(
        MalchaAccounting.disposalProfit(
          agreedOutgoingValueAfn: 200000,
          carryingCostAfn: 170000,
          directDisposalExpensesAfn: 5000,
        ),
        25000,
      );
    });

    test('calculates incoming vehicle opening cost with direct expenses', () {
      expect(
        MalchaAccounting.receivedVehicleOpeningCost(
          agreedIncomingValueAfn: 180000,
          directReceivingExpensesAfn: 3000,
        ),
        183000,
      );
    });
  });
}
