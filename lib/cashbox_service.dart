import 'package:sqflite/sqflite.dart';

const cashCurrencies = ['AFN', 'USD', 'PKR'];

double cashBalance(Iterable<Map<String, Object?>> entries, String currency) {
  var total = 0.0;
  for (final row in entries) {
    if (row['currency'] != currency) continue;
    final amount = (row['amount'] as num?)?.toDouble() ?? 0;
    total += row['direction'] == 'دخل' ? amount : -amount;
  }
  return total;
}

Future<void> createCashboxTable(DatabaseExecutor db) async {
  await db.execute('''CREATE TABLE IF NOT EXISTS cash_ledger(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    direction TEXT NOT NULL CHECK(direction IN ('دخل','خرج')),
    amount REAL NOT NULL CHECK(amount > 0),
    currency TEXT NOT NULL CHECK(currency IN ('AFN','USD','PKR')),
    date TEXT NOT NULL,
    category TEXT NOT NULL,
    sourceType TEXT NOT NULL DEFAULT 'manual',
    sourceId INTEGER,
    notes TEXT NOT NULL DEFAULT ''
  )''');
}
