import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/backup_service.dart';

Map<String, List<Map<String, Object?>>> validTables() => {
  'cars': [{'id': 1}],
  'deals': [{'id': 10, 'carId': 1, 'incomingCarId': null}],
  'partners': [{'id': 2}],
  'partner_ledger': [{'id': 20, 'partnerId': 2}],
  'car_acquisitions': [{'id': 30, 'carId': 1, 'dealId': 10}],
  'documents': [{'id': 40, 'carId': 1}],
  'barter_settlements': [{'id': 50, 'dealId': 10}],
  'cash_ledger': [{'id': 60, 'direction': 'دخل', 'amount': 100.0, 'currency': 'AFN', 'date': '2026-12-31', 'category': 'test', 'sourceType': 'deal', 'sourceId': 10}],
};

void main() {
  group('backup validation', () {
    test('accepts a complete backup with valid linked records', () {
      expect(() => validateBackupTables(validTables()), returnsNormally);
    });

    test('rejects duplicate row IDs before restore', () {
      final tables = validTables();
      tables['cars']!.add({'id': 1});
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects a deal linked to a missing car', () {
      final tables = validTables();
      tables['deals']![0]['carId'] = 999;
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects partner ledger entries linked to a missing partner', () {
      final tables = validTables();
      tables['partner_ledger']![0]['partnerId'] = 999;
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects a cash entry with an invalid currency', () {
      final tables = validTables();
      tables['cash_ledger']![0]['currency'] = 'EUR';
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects a cash entry linked to a missing deal', () {
      final tables = validTables();
      tables['cash_ledger']![0]['sourceId'] = 999;
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects settlements linked to a missing deal', () {
      final tables = validTables();
      tables['barter_settlements']![0]['dealId'] = 999;
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects a document linked to a missing deal', () {
      final tables = validTables();
      tables['documents']![0]['dealId'] = 999;
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('accepts a document without a deal link', () {
      final tables = validTables();
      tables['documents']![0]['dealId'] = null;
      expect(() => validateBackupTables(tables), returnsNormally);
    });
  });
}
