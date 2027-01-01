import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'cashbox_service.dart';

void validateBackupTables(Map<String, List<Map<String, Object?>>> tables) {
  final required = OfflineBackupService.tables;
  for (final table in required) {
    if (!tables.containsKey(table)) throw FormatException('جدول $table موجود نیست');
  }
  Set<int> ids(String table) {
    final result = <int>{};
    for (final row in tables[table]!) {
      final id = row['id'];
      if (id is! int || !result.add(id)) {
        throw FormatException('شناسه تکراری یا نامعتبر در جدول $table');
      }
    }
    return result;
  }
  final carIds = ids('cars');
  final dealIds = ids('deals');
  final partnerIds = ids('partners');
  ids('partner_ledger');
  ids('car_acquisitions');
  ids('documents');
  ids('barter_settlements');
  ids('cash_ledger');

  void requireReference(String table, String field, Set<int> allowed, {bool nullable = false}) {
    for (final row in tables[table]!) {
      final value = row[field];
      if (nullable && value == null) continue;
      if (value is! int || !allowed.contains(value)) {
        throw FormatException('ارجاع نامعتبر $table.$field');
      }
    }
  }
  requireReference('deals', 'carId', carIds);
  requireReference('deals', 'incomingCarId', carIds, nullable: true);
  requireReference('partner_ledger', 'partnerId', partnerIds);
  requireReference('car_acquisitions', 'carId', carIds);
  requireReference('car_acquisitions', 'dealId', dealIds, nullable: true);
  requireReference('documents', 'carId', carIds);
  requireReference('documents', 'dealId', dealIds, nullable: true);
  requireReference('barter_settlements', 'dealId', dealIds);
  for (final row in tables['cash_ledger']!) {
    if (row['direction'] != 'دخل' && row['direction'] != 'خرج') {
      throw const FormatException('جهت ثبت صندوق پول نامعتبر است');
    }
    final amount = row['amount'];
    if (amount is! num || !amount.isFinite || amount <= 0 ||
        !cashCurrencies.contains(row['currency'])) {
      throw const FormatException('مبلغ یا ارز ثبت صندوق پول نامعتبر است');
    }
    if (row['sourceType'] == 'deal' &&
        (row['sourceId'] is! int || !dealIds.contains(row['sourceId']))) {
      throw const FormatException('ارجاع معامله در صندوق پول نامعتبر است');
    }
  }
}

class OfflineBackupService {
  static const tables = <String>[
    'cars',
    'deals',
    'partners',
    'partner_ledger',
    'car_acquisitions',
    'documents',
    'barter_settlements',
    'cash_ledger',
  ];

  static Future<File> create(Database db) async {
    final rows = <String, List<Map<String, Object?>>>{};
    final files = <String, String>{};
    for (final table in tables) {
      final tableRows = await db.query(table);
      final savedRows = <Map<String, Object?>>[];
      for (final source in tableRows) {
        final row = Map<String, Object?>.from(source);
        final fields = table == 'cars'
            ? const ['photo']
            : table == 'documents'
                ? const ['path']
                : const <String>[];
        for (final field in fields) {
          final value = row[field];
          if (value is! String || value.isEmpty) continue;
          final file = File(value);
          if (!await file.exists()) {
            throw StateError('فایل وابسته به رکورد $table با شناسه ${row['id']} پیدا نشد؛ پشتیبان ناقص ساخته نشد.');
          }
          final key = '$table:${row['id']}:$field';
          files[key] = base64Encode(await file.readAsBytes());
          files['$key:ext'] = p.extension(value);
        }
        savedRows.add(row);
      }
      rows[table] = savedRows;
    }
    final payload = jsonEncode({
      'format': 'car_accounting_dari_backup',
      'schemaVersion': 12,
      'createdAt': DateTime.now().toIso8601String(),
      'tables': rows,
      'files': files,
    });
    final dir = Directory(p.join(Directory.systemTemp.path, 'car_accounting_backup'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, 'car-accounting-backup-${DateTime.now().millisecondsSinceEpoch}.json'));
    await file.writeAsString(payload, flush: true);
    return file;
  }

  static Future<void> restore(Database db, String raw) async {
    final decoded = jsonDecode(raw);
    if (decoded is! Map ||
        decoded['format'] != 'car_accounting_dari_backup' ||
        decoded['schemaVersion'] is! int ||
        (decoded['schemaVersion'] as int) > 12 ||
        decoded['tables'] is! Map ||
        decoded['files'] is! Map) {
      throw const FormatException('فایل پشتیبان معتبر نیست');
    }
    final sourceTables = decoded['tables'] as Map;
    final sourceFiles = decoded['files'] as Map;
    final restored = <String, List<Map<String, Object?>>>{};
    for (final table in tables) {
      final sourceRows = sourceTables[table];
      if (sourceRows is! List) throw FormatException('جدول $table موجود نیست');
      final rows = <Map<String, Object?>>[];
      for (final item in sourceRows) {
        if (item is! Map || item['id'] is! int) {
          throw const FormatException('ردیف اطلاعات خراب است');
        }
        final row = Map<String, Object?>.from(item);
        final fields = table == 'cars'
            ? const ['photo']
            : table == 'documents'
                ? const ['path']
                : const <String>[];
        for (final field in fields) {
          final key = '$table:${row['id']}:$field';
          final encoded = sourceFiles[key];
          final originalPath = row[field];
          if (originalPath is String && originalPath.isNotEmpty && encoded is! String) {
            throw FormatException('فایل عکس یا سند رکورد ${row['id']} در پشتیبان موجود نیست؛ بازیابی متوقف شد تا سندی از بین نرود.');
          }
          if (encoded is String) {
            // Decode during validation, before touching the live database.
            base64Decode(encoded);
          } else if (table == 'documents') {
            row[field] = '';
          } else {
            row[field] = null;
          }
        }
        rows.add(row);
      }
      restored[table] = rows;
    }
    validateBackupTables(restored);

    final writtenFiles = <File>[];
    try {
      for (final table in tables) {
        for (final row in restored[table]!) {
          final fields = table == 'cars'
              ? const ['photo']
              : table == 'documents'
                  ? const ['path']
                  : const <String>[];
          for (final field in fields) {
            final key = '$table:${row['id']}:$field';
            final encoded = sourceFiles[key];
            if (encoded is! String) continue;
            final extension = sourceFiles['$key:ext'] is String
                ? sourceFiles['$key:ext'] as String
                : '.jpg';
            if (extension.contains('/') || extension.contains('\\')) {
              throw const FormatException('پسوند فایل نامعتبر است');
            }
            final folder = table == 'cars' ? 'car_photos' : 'car_documents';
            final dir = Directory(p.join(await getDatabasesPath(), folder));
            await dir.create(recursive: true);
            final file = File(p.join(
              dir.path,
              'restored-${DateTime.now().microsecondsSinceEpoch}-${row['id']}-${writtenFiles.length}$extension',
            ));
            await file.writeAsBytes(base64Decode(encoded), flush: true);
            writtenFiles.add(file);
            row[field] = file.path;
          }
        }
      }
      await db.transaction((txn) async {
        for (final table in tables.reversed) {
          await txn.delete(table);
        }
        for (final table in tables) {
          for (final row in restored[table]!) {
            await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      });
    } catch (_) {
      for (final file in writtenFiles) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }
}
