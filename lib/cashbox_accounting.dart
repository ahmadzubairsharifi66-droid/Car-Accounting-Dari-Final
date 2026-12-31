import 'package:sqflite/sqflite.dart';

/// Stores actual cash movements separately in their original currency.
class CashboxAccounting {
  static Future<void> createTable(DatabaseExecutor db) async {
    await db.execute("""
      CREATE TABLE IF NOT EXISTS cashbox_ledger(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        dealId INTEGER,
        kind TEXT NOT NULL,
        direction TEXT NOT NULL CHECK(direction IN ('in','out')),
        amount REAL NOT NULL CHECK(amount > 0),
        currency TEXT NOT NULL CHECK(currency IN ('AFN','USD','PKR')),
        rateToAFN REAL NOT NULL,
        date TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT ''
      )
    """);
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cashbox_currency_date ON cashbox_ledger(currency,date,id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cashbox_deal ON cashbox_ledger(dealId)');
  }

  static Future<void> post({
    required DatabaseExecutor db,
    required int? dealId,
    required String kind,
    required String direction,
    required double amount,
    required String currency,
    required double rateToAFN,
    required String date,
    String notes = '',
  }) async {
    if (amount <= 0.009) return;
    if (!['in','out'].contains(direction) ||
        !['AFN','USD','PKR'].contains(currency) ||
        !rateToAFN.isFinite || rateToAFN <= 0) {
      throw ArgumentError('حرکت صندوق یا نرخ ارز نامعتبر است');
    }
    await db.insert('cashbox_ledger', {
      'dealId':dealId, 'kind':kind, 'direction':direction,
      'amount':amount, 'currency':currency, 'rateToAFN':rateToAFN,
      'date':date, 'notes':notes,
    });
  }

  static Future<Map<String,double>> balances(DatabaseExecutor db) async {
    final rows = await db.rawQuery("""
      SELECT currency,
        SUM(CASE WHEN direction='in' THEN amount ELSE -amount END) AS balance
      FROM cashbox_ledger GROUP BY currency
    """);
    final result = <String,double>{'AFN':0,'USD':0,'PKR':0};
    for (final row in rows) {
      result[row['currency'] as String] = (row['balance'] as num).toDouble();
    }
    return result;
  }

  static Future<void> postDeal({
    required DatabaseExecutor db,
    required int dealId,
    required String type,
    required double amount,
    required String currency,
    required double rate,
    required double commission,
    required double repair,
    required double transport,
    required String date,
  }) async {
    if (type == 'خرید') {
      await post(db:db,dealId:dealId,kind:'خرید موتر',direction:'out',
        amount:amount,currency:currency,rateToAFN:rate,date:date);
    } else if (type == 'فروش') {
      await post(db:db,dealId:dealId,kind:'فروش موتر',direction:'in',
        amount:amount,currency:currency,rateToAFN:rate,date:date);
    }
    for (final expense in <(String,double)>[
      ('کمیشن',commission), ('ترمیم',repair), ('انتقال',transport)
    ]) {
      await post(db:db,dealId:dealId,kind:expense.$1,direction:'out',
        amount:expense.$2,currency:currency,rateToAFN:rate,date:date);
    }
  }
}
