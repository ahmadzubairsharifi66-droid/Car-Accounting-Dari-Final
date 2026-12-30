import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/barter_accounting.dart';

void main() {
  group('calculateBarterSettlementSummary', () {
    test('calculates receivable and partial balance', () {
      final result = calculateBarterSettlementSummary(
        outgoingAFN: 120000,
        incomingAFN: 100000,
        settlements: [
          {'amountAFN': 5000, 'direction': 'دریافت'},
          {'amountAFN': 3000, 'direction': 'دریافت'},
        ],
      );
      expect(result.direction, 'دریافت');
      expect(result.settledAFN, 8000);
      expect(result.remainingAFN, 12000);
      expect(result.excessAFN, 0);
    });

    test('calculates payable and does not mix opposite-direction entries', () {
      final result = calculateBarterSettlementSummary(
        outgoingAFN: 90000,
        incomingAFN: 110000,
        settlements: [
          {'amountAFN': 4000, 'direction': 'پرداخت'},
          {'amountAFN': 9000, 'direction': 'دریافت'},
        ],
      );
      expect(result.direction, 'پرداخت');
      expect(result.settledAFN, 4000);
      expect(result.remainingAFN, 16000);
    });

    test('detects over-settlement instead of hiding it', () {
      final result = calculateBarterSettlementSummary(
        outgoingAFN: 50000,
        incomingAFN: 40000,
        settlements: [
          {'amountAFN': 12000, 'direction': 'دریافت'},
        ],
      );
      expect(result.remainingAFN, 0);
      expect(result.excessAFN, 2000);
      expect(result.isSettled, isTrue);
    });

    test('returns zero balance when exchanged values are equal', () {
      final result = calculateBarterSettlementSummary(
        outgoingAFN: 75000,
        incomingAFN: 75000,
        settlements: [
          {'amountAFN': 500, 'direction': 'دریافت'},
        ],
      );
      expect(result.direction, 'بدون تفاوت');
      expect(result.remainingAFN, 0);
      expect(result.settledAFN, 0);
    });

    test('ignores malformed, non-positive and wrong-direction entries', () {
      final result = calculateBarterSettlementSummary(
        outgoingAFN: 10000,
        incomingAFN: 7000,
        settlements: [
          {'amountAFN': 'bad', 'direction': 'دریافت'},
          {'amountAFN': -200, 'direction': 'دریافت'},
          {'amountAFN': 1000, 'direction': 'پرداخت'},
          {'amountAFN': 500, 'direction': 'دریافت'},
        ],
      );
      expect(result.settledAFN, 500);
      expect(result.remainingAFN, 2500);
    });
  });
}
