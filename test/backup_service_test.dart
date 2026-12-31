import 'package:flutter_test/flutter_test.dart';
import 'package:car_accounting_dari/backup_service.dart';

Map<String, List<Map<String, Object?>>> emptyBackupTables() => {
  for (final table in OfflineBackupService.tables) table: <Map<String, Object?>>[],
};

void main() {
  group('backup validation', () {
    test('accepts a complete empty backup', () {
      expect(() => validateBackupTables(emptyBackupTables()), returnsNormally);
    });

    test('rejects a backup missing a required table', () {
      final tables = emptyBackupTables()..remove('barter_settlements');
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects a deal referencing a car that is not in the backup', () {
      final tables = emptyBackupTables();
      tables['deals'] = [
        {'id': 1, 'carId': 999, 'incomingCarId': null},
      ];
      expect(() => validateBackupTables(tables), throwsFormatException);
    });

    test('rejects duplicate record identifiers', () {
      final tables = emptyBackupTables();
      tables['cars'] = [
        {'id': 1},
        {'id': 1},
      ];
      expect(() => validateBackupTables(tables), throwsFormatException);
    });
  });
}
