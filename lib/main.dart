import 'dart:io';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' as intl;
import 'package:path_provider/path_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  runApp(const CarApp());
}

class Store {
  static late Database db;
  static Future<void> init() async {
    final dir = await getDatabasesPath();
    db = await openDatabase(p.join(dir, 'car_accounting_dari.db'), version: 7,
      onCreate: (d, v) async {
        await d.execute("CREATE TABLE cars(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, plate TEXT, buy REAL, buyDate TEXT, buyRate REAL, buyCurrency TEXT NOT NULL DEFAULT 'USD', photo TEXT, notes TEXT, status TEXT NOT NULL DEFAULT 'inventory')");
        await d.execute('CREATE TABLE deals(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER, type TEXT, amount REAL, currency TEXT, date TEXT, rate REAL, person TEXT, commission REAL DEFAULT 0, buyCommission REAL NOT NULL DEFAULT 0, sellCommission REAL NOT NULL DEFAULT 0, repair REAL, notes TEXT)');
        await d.execute('CREATE TABLE partners(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, capital REAL, withdrawn REAL, profit REAL)');
        await d.execute('CREATE TABLE documents(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, kind TEXT NOT NULL, path TEXT NOT NULL, createdAt TEXT NOT NULL, notes TEXT)');
        await d.execute('CREATE TABLE partner_entries(id INTEGER PRIMARY KEY AUTOINCREMENT, partnerId INTEGER NOT NULL, kind TEXT NOT NULL, amount REAL NOT NULL, date TEXT NOT NULL, notes TEXT)');
        await d.execute('ALTER TABLE deals ADD COLUMN secondCarId INTEGER');
        await d.execute('ALTER TABLE deals ADD COLUMN firstCarValue REAL');
        await d.execute('ALTER TABLE deals ADD COLUMN secondCarValue REAL');
        await d.execute('ALTER TABLE deals ADD COLUMN cashDifference REAL DEFAULT 0');
        await d.execute("CREATE TABLE IF NOT EXISTS malcha_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, outgoingCarId INTEGER NOT NULL, incomingCarId INTEGER NOT NULL, tradeDate TEXT NOT NULL, tradeRate REAL NOT NULL DEFAULT 1, currency TEXT NOT NULL DEFAULT 'AFN', outgoingValue REAL NOT NULL, incomingValue REAL NOT NULL, outgoingValueAfn REAL NOT NULL, incomingValueAfn REAL NOT NULL, cashNetAfn REAL NOT NULL DEFAULT 0, receivableAfn REAL NOT NULL DEFAULT 0, notes TEXT, status TEXT NOT NULL DEFAULT 'completed', createdAt TEXT NOT NULL)");
        await d.execute("CREATE TABLE IF NOT EXISTS malcha_settlements(id INTEGER PRIMARY KEY AUTOINCREMENT, malchaId INTEGER NOT NULL, amountAfn REAL NOT NULL, paidAt TEXT NOT NULL, method TEXT NOT NULL, notes TEXT)");
        await d.execute("CREATE TABLE IF NOT EXISTS malcha_expenses(id INTEGER PRIMARY KEY AUTOINCREMENT, malchaId INTEGER NOT NULL, carId INTEGER, kind TEXT NOT NULL, amount REAL NOT NULL, currency TEXT NOT NULL, rate REAL NOT NULL, amountAfn REAL NOT NULL, paidBy TEXT, notes TEXT)");
        await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_outgoing_car ON malcha_transactions(outgoingCarId)");
        await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_incoming_car ON malcha_transactions(incomingCarId)");
        await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_settlements_tx ON malcha_settlements(malchaId)");


      },
      onUpgrade: (d, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await d.execute('CREATE TABLE documents(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, kind TEXT NOT NULL, path TEXT NOT NULL, createdAt TEXT NOT NULL, notes TEXT)');
        }
        if (oldVersion < 3) {
          await d.execute('CREATE TABLE partner_entries(id INTEGER PRIMARY KEY AUTOINCREMENT, partnerId INTEGER NOT NULL, kind TEXT NOT NULL, amount REAL NOT NULL, date TEXT NOT NULL, notes TEXT)');
          await d.execute("INSERT INTO partner_entries(partnerId,kind,amount,date,notes) SELECT id,'سرمایه اولیه',capital,datetime('now'),'ثبت از حساب قبلی' FROM partners WHERE capital>0");
          await d.execute("INSERT INTO partner_entries(partnerId,kind,amount,date,notes) SELECT id,'برداشت قبلی',withdrawn,datetime('now'),'ثبت از حساب قبلی' FROM partners WHERE withdrawn>0");
          await d.execute("INSERT INTO partner_entries(partnerId,kind,amount,date,notes) SELECT id,'مفاد قبلی',profit,datetime('now'),'ثبت از حساب قبلی' FROM partners WHERE profit>0");
        }
        if (oldVersion < 4) {
          await d.execute('ALTER TABLE deals ADD COLUMN secondCarId INTEGER');
          await d.execute('ALTER TABLE deals ADD COLUMN firstCarValue REAL');
          await d.execute('ALTER TABLE deals ADD COLUMN secondCarValue REAL');
          await d.execute('ALTER TABLE deals ADD COLUMN cashDifference REAL DEFAULT 0');

        }
        if (oldVersion < 5) {
          await d.execute("ALTER TABLE cars ADD COLUMN buyCurrency TEXT NOT NULL DEFAULT 'USD'");
          await d.execute('ALTER TABLE deals ADD COLUMN buyCommission REAL NOT NULL DEFAULT 0');
          await d.execute('ALTER TABLE deals ADD COLUMN sellCommission REAL NOT NULL DEFAULT 0');
          await d.execute("UPDATE deals SET buyCommission=COALESCE(commission,0) WHERE type='خرید'");
          await d.execute("UPDATE deals SET sellCommission=COALESCE(commission,0) WHERE type='فروش'");
        }
        if (oldVersion < 6) {
          await d.execute("ALTER TABLE cars ADD COLUMN status TEXT NOT NULL DEFAULT 'inventory'");
        }
        if (oldVersion < 7) {
          // Existing v6 installations already have the earlier malcha table.
          // Add the v7 columns without dropping historical records.
          final existing = await d.rawQuery("PRAGMA table_info(malcha_transactions)");
          final existingNames = existing.map((x) => x['name'].toString()).toSet();
          final additions = <String, String>{
            'outgoingCarId':'INTEGER',
            'incomingCarId':'INTEGER',
            'tradeRate':'REAL NOT NULL DEFAULT 1',
            'currency':"TEXT NOT NULL DEFAULT 'AFN'",
            'outgoingValue':'REAL NOT NULL DEFAULT 0',
            'incomingValue':'REAL NOT NULL DEFAULT 0',
            'outgoingValueAfn':'REAL NOT NULL DEFAULT 0',
            'incomingValueAfn':'REAL NOT NULL DEFAULT 0',
          };
          for (final entry in additions.entries) {
            if (!existingNames.contains(entry.key)) {
              await d.execute('ALTER TABLE malcha_transactions ADD COLUMN ${entry.key} ${entry.value}');
            }
          }
        await d.execute("CREATE TABLE IF NOT EXISTS malcha_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, outgoingCarId INTEGER NOT NULL, incomingCarId INTEGER NOT NULL, tradeDate TEXT NOT NULL, tradeRate REAL NOT NULL DEFAULT 1, currency TEXT NOT NULL DEFAULT 'AFN', outgoingValue REAL NOT NULL, incomingValue REAL NOT NULL, outgoingValueAfn REAL NOT NULL, incomingValueAfn REAL NOT NULL, cashNetAfn REAL NOT NULL DEFAULT 0, receivableAfn REAL NOT NULL DEFAULT 0, notes TEXT, status TEXT NOT NULL DEFAULT 'completed', createdAt TEXT NOT NULL)");
        await d.execute("CREATE TABLE IF NOT EXISTS malcha_settlements(id INTEGER PRIMARY KEY AUTOINCREMENT, malchaId INTEGER NOT NULL, amountAfn REAL NOT NULL, paidAt TEXT NOT NULL, method TEXT NOT NULL, notes TEXT)");
        await d.execute("CREATE TABLE IF NOT EXISTS malcha_expenses(id INTEGER PRIMARY KEY AUTOINCREMENT, malchaId INTEGER NOT NULL, carId INTEGER, kind TEXT NOT NULL, amount REAL NOT NULL, currency TEXT NOT NULL, rate REAL NOT NULL, amountAfn REAL NOT NULL, paidBy TEXT, notes TEXT)");
        await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_outgoing_car ON malcha_transactions(outgoingCarId)");
        await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_incoming_car ON malcha_transactions(incomingCarId)");
        await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_settlements_tx ON malcha_settlements(malchaId)");
          await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_outgoing_car ON malcha_transactions(outgoingCarId)");
          await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_incoming_car ON malcha_transactions(incomingCarId)");
          await d.execute("CREATE INDEX IF NOT EXISTS idx_malcha_settlements_tx ON malcha_settlements(malchaId)");
        }
      });
  }
  static Future<List<Map<String,dynamic>>> rows(String table) => db.query(table, orderBy:'id DESC');
}


/// Accounting arithmetic for a two-vehicle exchange. Values are AFN after
/// conversion with the exchange rate saved on the individual transaction.
class MalchaAccounting {
  static double balanceDifference({required double outgoingValueAfn, required double incomingValueAfn, required double cashNetAfn, required double receivableAfn}) =>
      (outgoingValueAfn - incomingValueAfn) - (cashNetAfn + receivableAfn);
  static double disposalProfit({required double agreedOutgoingValueAfn, required double carryingCostAfn, required double directDisposalExpensesAfn}) =>
      agreedOutgoingValueAfn - carryingCostAfn - directDisposalExpensesAfn;
  static double receivedVehicleOpeningCost({required double agreedIncomingValueAfn, required double directReceivingExpensesAfn}) =>
      agreedIncomingValueAfn + directReceivingExpensesAfn;
  static void validate({required int outgoingCarId, required int incomingCarId, required double outgoingValueAfn, required double incomingValueAfn, required double cashNetAfn, required double receivableAfn, double toleranceAfn = 0.01}) {
    if (outgoingCarId == incomingCarId) throw ArgumentError('یک موتر نمی‌تواند در هر دو طرف مالچه باشد.');
    if (outgoingValueAfn <= 0 || incomingValueAfn <= 0) throw ArgumentError('ارزش توافقی هر دو موتر باید بیشتر از صفر باشد.');
    final difference = balanceDifference(outgoingValueAfn: outgoingValueAfn, incomingValueAfn: incomingValueAfn, cashNetAfn: cashNetAfn, receivableAfn: receivableAfn);
    if (difference.abs() > toleranceAfn) throw ArgumentError('تسویه مالچه توازن ندارد؛ اختلاف: ${difference.toStringAsFixed(2)} AFN');
  }
}

class CarApp extends StatelessWidget {
  const CarApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner:false, title:'حسابداری موترفروشی',
    theme:ThemeData(useMaterial3:true, colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff123b63)), scaffoldBackgroundColor:const Color(0xfff4f6f9), fontFamily:'Arial'),
    home:const Directionality(textDirection:TextDirection.rtl, child: Home()));
}

class Home extends StatefulWidget { const Home({super.key}); @override State<Home> createState()=>_HomeState(); }
class _HomeState extends State<Home> {
  double toAfn(dynamic amount,dynamic currency,dynamic rate){final n=double.tryParse('${amount??0}')??0;final r=double.tryParse('${rate??1}')??1;return '${currency??'AFN'}'=='AFN'?n:n*r;}
  Future<String> keepImage(XFile x) async {final dir=await getApplicationDocumentsDirectory();final ext=p.extension(x.path).isEmpty?'.jpg':p.extension(x.path);final target=p.join(dir.path,'car_${DateTime.now().microsecondsSinceEpoch}$ext');return (await File(x.path).copy(target)).path;}
  int tab=0; List<Map<String,dynamic>> cars=[], deals=[], partners=[];
  @override void initState(){super.initState(); refresh();}
  Future<void> refresh() async { cars=await Store.rows('cars'); deals=await Store.rows('deals'); partners=await Store.rows('partners'); if(mounted)setState((){}); }
  @override Widget build(BuildContext context){
    final pages=[dashboard(),carPage(),dealPage(),partnerPage()];
    return Scaffold(appBar:AppBar(title:const Text('حسابداری موترفروشی'),centerTitle:true),
      body:pages[tab],
      floatingActionButton: tab==1 ? FloatingActionButton.extended(onPressed:addCar,icon:const Icon(Icons.add),label:const Text('ثبت موتر')) : tab==2 ? FloatingActionButton.extended(onPressed:addDeal,icon:const Icon(Icons.add),label:const Text('ثبت معامله')) : tab==3 ? FloatingActionButton.extended(onPressed:addPartner,icon:const Icon(Icons.add),label:const Text('شریک جدید')) : null,
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [
        NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'خانه'),
        NavigationDestination(icon:Icon(Icons.directions_car),label:'موترها'),
        NavigationDestination(icon:Icon(Icons.receipt_long),label:'معاملات'),
        NavigationDestination(icon:Icon(Icons.people),label:'شرکا')]));
  }
  Widget dashboard()=>RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('خلاصه حساب',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
    Row(children:[metric('تعداد موترها',cars.length.toString(),Icons.directions_car),metric('تعداد معاملات',deals.length.toString(),Icons.receipt)]),
    Row(children:[metric('سرمایه شرکا',sum('capital').toStringAsFixed(0),Icons.account_balance),metric('برداشت شرکا',sum('withdrawn').toStringAsFixed(0),Icons.payments)]),
    const SizedBox(height:18),const Text('آخرین معاملات',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    ...deals.take(8).map((d)=>ListTile(leading:const Icon(Icons.receipt),title:Text('${d['type']} - ${d['amount']} ${d['currency']}'),subtitle:Text('${d['date']} | نرخ: ${d['rate']}')))
  ]));
  double sum(String key)=>partners.fold(0.0,(a,b)=>a+(double.tryParse('${b[key]}')??0));
  Widget metric(String label,String value,IconData icon)=>Expanded(child:Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[Icon(icon,size:28),Text(value,style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),Text(label)]))));
  Widget carPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:cars.map((c)=>Card(child:ListTile(leading:const Icon(Icons.directions_car),title:Text(c['name']??''),subtitle:Text('پلیت: ${c['plate']??'-'} | خرید: ${c['buy']??0} | وضعیت: ${c['status']=='exchanged'?'واگذار شده':'موجود'}'),onTap:()=>showCar(c),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('cars',c['id']))))).toList()));
  Widget dealPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:deals.map((d)=>Card(child:ListTile(leading:const Icon(Icons.receipt_long),title:Text('${d['type']} - ${d['amount']} ${d['currency']}'),subtitle:Text('${d['date']} | نرخ ${d['rate']} | کمیشن ${d['commission']}'),onTap:()=>showDeal(d),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('deals',d['id']))))).toList()));
  Widget partnerPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:partners.map((x){
    final capital=(double.tryParse('${x['capital']}')??0);
    final withdrawn=(double.tryParse('${x['withdrawn']}')??0);
    final profit=(double.tryParse('${x['profit']}')??0);
    final debt=(withdrawn-capital-profit).clamp(0.0,double.infinity);
    return Card(child:ListTile(
      leading:const Icon(Icons.person),
      title:Text(x['name']??''),
      subtitle:Text('سرمایه: ${capital.toStringAsFixed(2)} | برداشت: ${withdrawn.toStringAsFixed(2)} | مفاد: ${profit.toStringAsFixed(2)}\nبدهکاری به حساب: ${debt.toStringAsFixed(2)}'),
      isThreeLine:true,
      onTap:()=>editPartner(x),
      trailing:Wrap(spacing:0,children:[
        IconButton(tooltip:'ثبت سرمایه، برداشت یا مفاد',icon:const Icon(Icons.add_card),onPressed:()=>recordPartnerMovement(x)),
        IconButton(tooltip:'تاریخچه حساب',icon:const Icon(Icons.history),onPressed:()=>showPartnerHistory(x)),
        IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('partners',x['id']))
      ])
    ));
  }).toList()));
  Future<void> delete(String table,int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأیید حذف'),
        content: const Text('آیا مطمئن هستید؟ این عمل قابل برگشت نیست.'),
        actions: [
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true) return;
    // Preserve accounting history: a vehicle or exchange deal that has
    // financial activity must never be hard-deleted from the inventory.
    if (table == 'cars') {
      final malchaRows = await Store.db.rawQuery(
        'SELECT id FROM malcha_transactions WHERE outgoingCarId=? OR incomingCarId=? LIMIT 1',
        [id, id],
      );
      final dealRows = await Store.db.rawQuery(
        'SELECT id FROM deals WHERE carId=? OR secondCarId=? LIMIT 1',
        [id, id],
      );
      if (malchaRows.isNotEmpty || dealRows.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('این موتر سابقه مالی یا مالچه دارد؛ برای حفظ حسابداری حذف مستقیم آن مجاز نیست. وضعیت موتر را اصلاح کنید.'),
        ));
        return;
      }
    }
    if (table == 'deals') {
      final selected = await Store.db.query('deals', where:'id=?', whereArgs:[id], limit:1);
      if (selected.isNotEmpty && selected.first['type'] == 'مالچه/تبدیلی') {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('حذف مستقیم مالچه غیرفعال است؛ ابتدا باید برگشت کامل دو موتر و تسویه‌ها پیاده‌سازی شود.'),
        ));
        return;
      }
    }
    await Store.db.transaction((txn) async {
      if (table == 'partners') {
        await txn.delete('partner_entries', where:'partnerId=?', whereArgs:[id]);
      }
      await txn.delete(table, where:'id=?', whereArgs:[id]);
    });
    await refresh();
  }
  Future<void> showCar(Map<String,dynamic> c) async {
    final docs = await Store.db.query('documents', where:'carId=?', whereArgs:[c['id']], orderBy:'id DESC');
    final carDeals = await Store.db.query('deals', where:'(carId=? OR secondCarId=?) AND type!=?', whereArgs:[c['id'],c['id'],'مالچه/تبدیلی'], orderBy:'date DESC');
    final malchaOut = await Store.db.query('malcha_transactions', where:'outgoingCarId=?', whereArgs:[c['id']], orderBy:'tradeDate DESC');
    final malchaIn = await Store.db.query('malcha_transactions', where:'incomingCarId=?', whereArgs:[c['id']], orderBy:'tradeDate DESC');
    final sales=carDeals.where((d)=>d['type']=='فروش' && d['carId']==c['id']).fold<double>(0,(a,d)=>a+toAfn(d['amount'],d['currency'],d['rate']));
    final extraBuys=carDeals.where((d)=>d['type']=='خرید' && d['carId']==c['id']).fold<double>(0,(a,d)=>a+toAfn(d['amount'],d['currency'],d['rate']));
    final buyFees=carDeals.where((d)=>d['carId']==c['id'] && d['type']=='خرید').fold<double>(0,(a,d)=>a+toAfn(d['buyCommission']??d['commission']??0,d['currency'],d['rate']));
    final sellFees=carDeals.where((d)=>d['carId']==c['id'] && d['type']=='فروش').fold<double>(0,(a,d)=>a+toAfn(d['sellCommission']??d['commission']??0,d['currency'],d['rate']));
    final repairs=carDeals.where((d)=>d['carId']==c['id']).fold<double>(0,(a,d)=>a+toAfn(d['repair'],d['currency'],d['rate']));
    final fees=buyFees+sellFees+repairs;
    // The malcha ledger is the source of truth. Outgoing value is disposal
    // proceeds; incoming value is the received vehicle's opening cost basis.
    // Never count the received vehicle as income or double-count cash settlement.
    final exchangeOut=malchaOut.fold<double>(0,(a,d)=>a+(double.tryParse('${d['outgoingValueAfn']}')??0));
    final exchangeIn=malchaIn.fold<double>(0,(a,d)=>a+(double.tryParse('${d['incomingValueAfn']}')??0));
    final baseCost=toAfn(c['buy'],c['buyCurrency']??'USD',c['buyRate']);
    final totalCost=baseCost+extraBuys+fees;
    final estimatedProfit = sales + exchangeOut - totalCost;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('این موتر سابقه مالی یا مالچه دارد؛ برای حفظ حسابداری حذف مستقیم آن مجاز نیست. وضعیت موتر را اصلاح کنید.'),
        ));
        return;
      }
    }
    if (table == 'deals') {
      final selected = await Store.db.query('deals', where:'id=?', whereArgs:[id], limit:1);
      if (selected.isNotEmpty && selected.first['type'] == 'مالچه/تبدیلی') {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('حذف مستقیم مالچه غیرفعال است؛ ابتدا باید برگشت کامل دو موتر و تسویه‌ها پیاده‌سازی شود.'),
        ));
        return;
      }
    }
    await Store.db.transaction((txn) async {
      if (table == 'partners') {
        await txn.delete('partner_entries', where:'partnerId=?', whereArgs:[id]);
      }
      await txn.delete(table, where:'id=?', whereArgs:[id]);
    });
    await refresh();
  }
  Future<void> showCar(Map<String,dynamic> c) async {
    final docs = await Store.db.query('documents', where:'carId=?', whereArgs:[c['id']], orderBy:'id DESC');
    final carDeals = await Store.db.query('deals', where:'carId=? OR secondCarId=?', whereArgs:[c['id'],c['id']], orderBy:'date DESC');
    final sales=carDeals.where((d)=>d['type']=='فروش' && d['carId']==c['id']).fold<double>(0,(a,d)=>a+toAfn(d['amount'],d['currency'],d['rate']));
    final extraBuys=carDeals.where((d)=>d['type']=='خرید' && d['carId']==c['id']).fold<double>(0,(a,d)=>a+toAfn(d['amount'],d['currency'],d['rate']));
    final buyFees=carDeals.where((d)=>d['carId']==c['id'] && d['type']=='خرید').fold<double>(0,(a,d)=>a+toAfn(d['buyCommission']??d['commission']??0,d['currency'],d['rate']));
    final sellFees=carDeals.where((d)=>d['carId']==c['id'] && d['type']=='فروش').fold<double>(0,(a,d)=>a+toAfn(d['sellCommission']??d['commission']??0,d['currency'],d['rate']));
    final repairs=carDeals.where((d)=>d['carId']==c['id']).fold<double>(0,(a,d)=>a+toAfn(d['repair'],d['currency'],d['rate']));
    final fees=buyFees+sellFees+repairs;
        final exchangeOut=carDeals.where((d)=>d['type']=='مالچه/تبدیلی').fold<double>(0,(a,d)=>a+(d['carId']==c['id']?(double.tryParse('${d['firstCarValue']??0}')??0):(d['secondCarId']==c['id']?(double.tryParse('${d['secondCarValue']??0}')??0):0)));
    final exchangeIn=carDeals.where((d)=>d['type']=='مالچه/تبدیلی').fold<double>(0,(a,d)=>a+(d['carId']==c['id']?(double.tryParse('${d['secondCarValue']??0}')??0):(d['secondCarId']==c['id']?(double.tryParse('${d['firstCarValue']??0}')??0):0)));
    final cashReceived=carDeals.where((d)=>d['type']=='مالچه/تبدیلی').fold<double>(0,(a,d)=>a+(d['carId']==c['id']?(double.tryParse('${d['cashDifference']??0}')??0):(d['secondCarId']==c['id']?-(double.tryParse('${d['cashDifference']??0}')??0):0)));
    final baseCost=toAfn(c['buy'],c['buyCurrency']??'USD',c['buyRate']);
    final totalCost=baseCost+extraBuys+fees;
    final cashPaid=cashReceived<0?cashReceived.abs():0;
    // Cash paid during an exchange is an acquisition cost of this vehicle.
    // Cash received is already included in net exchange proceeds, never in costs.
    final totalCostIncludingExchangeCash = totalCost + cashPaid;
    final netExchangeCashReceived = cashReceived > 0 ? cashReceived : 0;
    final estimatedProfit = sales + exchangeIn + netExchangeCashReceived - totalCostIncludingExchangeCash;
    if (!mounted) return;
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:Text(c['name'] ?? 'موتر'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(c['photo'] != null && File(c['photo']).existsSync()) Image.file(File(c['photo']),height:150,fit:BoxFit.cover),
        Text('پلیت: ${c['plate']}\nقیمت خرید: ${c['buy']}\nتاریخ خرید: ${c['buyDate']}\nنرخ ارز: ${c['buyRate']}\nیادداشت: ${c['notes']}'),
        const Divider(),
        const Text('خلاصه حساب موتر (مبالغ معادل افغانی)',style:TextStyle(fontWeight:FontWeight.bold)),
        Text('عواید فروش: ${sales.toStringAsFixed(2)} AFN\nارزش توافقی موتر داده‌شده در مالچه: ${exchangeOut.toStringAsFixed(2)} AFN\nارزش توافقی موتر دریافت‌شده در مالچه (مبنای خرید): ${exchangeIn.toStringAsFixed(2)} AFN\nقیمت خرید ثبت‌شده: ${baseCost.toStringAsFixed(2)} AFN\nخریدهای اضافی: ${extraBuys.toStringAsFixed(2)} AFN\nکمیشن و ترمیم: ${fees.toStringAsFixed(2)} AFN'),
        Text('مجموع مصارف ثبت‌شده: ${totalCost.toStringAsFixed(2)} AFN',style:const TextStyle(fontWeight:FontWeight.bold)),
        Text('${estimatedProfit>=0?'سود':'زیان'} تخمینی: ${estimatedProfit.abs().toStringAsFixed(2)} AFN',style:TextStyle(fontWeight:FontWeight.bold,color:estimatedProfit>=0?Colors.green:Colors.red)),
        const SizedBox(height:12),const Text('اسناد موتر',style:TextStyle(fontWeight:FontWeight.bold)),
        ...docs.map((d)=>ListTile(dense:true,leading:const Icon(Icons.description),title:Text((d['kind'] ?? 'سند').toString()),subtitle:Text((d['createdAt'] ?? '').toString()),onTap:(){final path=d['path'] as String;if(File(path).existsSync())showDialog(context:ctx,builder:(_)=>Dialog(child:Image.file(File(path),fit:BoxFit.contain)));})),
        OutlinedButton.icon(onPressed:()async{
          final kind=await showDialog<String>(context:ctx,builder:(dctx)=>AlertDialog(title:const Text('نوع سند'),actions:[
            TextButton(onPressed:()=>Navigator.pop(dctx,'سند خرید'),child:const Text('سند خرید')),
            TextButton(onPressed:()=>Navigator.pop(dctx,'سند فروش'),child:const Text('سند فروش')),
          ]));
          if(kind==null)return;
          final source=await showModalBottomSheet<ImageSource>(context:ctx,builder:(bctx)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
            ListTile(leading:const Icon(Icons.camera_alt),title:const Text('گرفتن عکس'),onTap:()=>Navigator.pop(bctx,ImageSource.camera)),
            ListTile(leading:const Icon(Icons.photo_library),title:const Text('انتخاب از گالری'),onTap:()=>Navigator.pop(bctx,ImageSource.gallery)),
          ])));
          if(source==null)return;
          final x=await ImagePicker().pickImage(source:source,imageQuality:85);
          if(x==null)return;
          final stored=await keepImage(x);
          await Store.db.insert('documents',{'carId':c['id'],'kind':kind,'path':stored,'createdAt':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),'notes':''});
          if(ctx.mounted)Navigator.pop(ctx);
          await showCar(c);
        },icon:const Icon(Icons.add_a_photo),label:const Text('افزودن سند خرید یا فروش')),
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن')),
        FilledButton.icon(onPressed:()async{
          Navigator.pop(ctx);
          await editCar(c);
        },icon:const Icon(Icons.edit),label:const Text('اصلاح مشخصات'))
      ]
    ));
  }
  Future<void> editCar(Map<String,dynamic> car) async {
    final name=TextEditingController(text:'${car['name'] ?? ''}');
    final plate=TextEditingController(text:'${car['plate'] ?? ''}');
    final buy=TextEditingController(text:'${car['buy'] ?? ''}');
    final buyCurrency=TextEditingController(text:'${car['buyCurrency']??'USD'}');
    final rate=TextEditingController(text:'${car['buyRate'] ?? ''}');
    final notes=TextEditingController(text:'${car['notes'] ?? ''}');
    String? photo=car['photo'] as String?;
    final picker=ImagePicker();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('اصلاح مشخصات موتر'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        field(name,'نام/مدل موتر'),field(plate,'نمبر پلیت'),field(buy,'قیمت خرید'),field(buyCurrency,'واحد پول خرید (AFN/USD/PKR)'),field(rate,'نرخ ارز خرید'),field(notes,'یادداشت'),
        OutlinedButton.icon(onPressed:()async{
          final x=await picker.pickImage(source:ImageSource.camera,imageQuality:85);
          if(x!=null){photo=await keepImage(x);if(ctx.mounted)(ctx as Element).markNeedsBuild();}
        },icon:const Icon(Icons.camera_alt),label:const Text('تغییر عکس با دوربین')),
        OutlinedButton.icon(onPressed:()async{
          final x=await picker.pickImage(source:ImageSource.gallery,imageQuality:85);
          if(x!=null){photo=await keepImage(x);if(ctx.mounted)(ctx as Element).markNeedsBuild();}
        },icon:const Icon(Icons.photo_library),label:const Text('تغییر عکس از گالری')),
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final price=double.tryParse(buy.text), exchangeRate=double.tryParse(rate.text);
          if(name.text.trim().isEmpty || price==null || price<=0 || !['AFN','USD','PKR'].contains(buyCurrency.text.trim().toUpperCase()) || exchangeRate==null || exchangeRate<=0){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام موتر، قیمت خرید و نرخ ارز معتبر را وارد کنید.')));
            return;
          }
          await Store.db.update('cars',{
            'name':name.text.trim(),'plate':plate.text.trim(),'buy':price,
            'buyRate':exchangeRate,'buyCurrency':buyCurrency.text.trim().toUpperCase(),'photo':photo,'notes':notes.text
          },where:'id=?',whereArgs:[car['id']]);
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره اصلاحات'))
      ]
    ));
  }
  Future<void> showDeal(Map<String,dynamic> d) async {
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:Text(d['type'] ?? 'معامله'),
      content:Text('مبلغ: ${d['amount']} ${d['currency']}\nتاریخ: ${d['date']}\nنرخ: ${d['rate']}\nطرف معامله: ${d['person']}\nکمیشن: ${d['commission']}\nترمیم: ${d['repair']}\nیادداشت: ${d['notes']}'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن')),
        FilledButton.icon(onPressed:()async{Navigator.pop(ctx);await editDeal(d);},icon:const Icon(Icons.edit),label:const Text('ویرایش معامله'))
      ]));
  }
  Future<void> editDeal(Map<String,dynamic> d) async {
    // Legacy malcha records are mirrored in a separate ledger. Until the
    // linked ledger update/reversal is implemented atomically, block edits
    // here rather than leaving the two accounting records inconsistent.
    if (d['type'] == 'مالچه/تبدیلی') {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('اصلاح مستقیم مالچه فعلاً بسته است تا هر دو موتر و دفتر مالچه یک‌جا و بدون اختلاف اصلاح شوند.'),
      ));
      return;
    }
    final amount=TextEditingController(text:'${d['amount']}');
    final date=TextEditingController(text:'${d['date'] ?? ''}');
    final rate=TextEditingController(text:'${d['rate']}');
    final person=TextEditingController(text:d['person'] ?? '');
    final buyCommission=TextEditingController(text:'${d['buyCommission'] ?? (d['type']=='خرید'?d['commission']??0:0)}');
    final sellCommission=TextEditingController(text:'${d['sellCommission'] ?? (d['type']=='فروش'?d['commission']??0:0)}');
    final repair=TextEditingController(text:'${d['repair'] ?? 0}');
    final notes=TextEditingController(text:d['notes'] ?? '');
    String type=d['type'] ?? 'خرید',currency=d['currency'] ?? 'AFN';
    int? carId=d['carId'] as int?,secondCarId=d['secondCarId'] as int?;
    final firstValue=TextEditingController(text:'${d['firstCarValue']??''}');
    final secondValue=TextEditingController(text:'${d['secondCarValue']??''}');
    final cashDifference=TextEditingController(text:'${d['cashDifference']??0}');
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(
      title:const Text('اصلاح معامله'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع معامله'),items:['خرید','فروش','مالچه/تبدیلی'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>type=v!)),
        if(cars.isNotEmpty) DropdownButtonFormField<int>(value:carId,decoration:const InputDecoration(labelText:'موتر'),items:cars.map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text(c['name']))).toList(),onChanged:(v)=>set(()=>carId=v)),
        if(type=='مالچه/تبدیلی' && cars.length>1) ...[
          DropdownButtonFormField<int>(value:secondCarId,decoration:const InputDecoration(labelText:'موتر دوم'),items:cars.where((c)=>c['id']!=carId).map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text(c['name']))).toList(),onChanged:(v)=>set(()=>secondCarId=v)),
          field(firstValue,'ارزش موتر اول به افغانی'),field(secondValue,'ارزش موتر دوم به افغانی'),field(cashDifference,'تفاوت نقدی؛ دریافتی مثبت، پرداختی منفی')
        ],
        field(date,'تاریخ و ساعت (YYYY-MM-DD HH:mm)'),
        field(amount,'مبلغ'),
        DropdownButtonFormField<String>(value:currency,decoration:const InputDecoration(labelText:'واحد پول'),items:['AFN','USD','PKR'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>currency=v!)),
        field(rate,'نرخ ارز همین معامله (هر واحد به افغانی)'),field(person,'طرف معامله'),field(buyCommission,'کمیشن خرید'),field(sellCommission,'کمیشن فروش'),field(repair,'مصارف ترمیم'),field(notes,'یادداشت')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final a=double.tryParse(amount.text),r=double.tryParse(rate.text);
          final parsedDate=DateTime.tryParse(date.text.trim());
          final buyFee=double.tryParse(buyCommission.text),sellFee=double.tryParse(sellCommission.text),repairCost=double.tryParse(repair.text);
          final v1=double.tryParse(firstValue.text),v2=double.tryParse(secondValue.text),cash=double.tryParse(cashDifference.text);
          final exchangeInvalid=type=='مالچه/تبدیلی' && (secondCarId==null || secondCarId==carId || v1==null || v1<=0 || v2==null || v2<=0 || cash==null);
          if(carId==null||a==null||a<=0||r==null||r<=0||parsedDate==null||buyFee==null||buyFee<0||sellFee==null||sellFee<0||repairCost==null||repairCost<0||exchangeInvalid){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تاریخ، مبلغ، نرخ، کمیشن یا ترمیم معتبر نیست. تاریخ را به شکل YYYY-MM-DD HH:mm بنویسید.')));
            return;
          }
          await Store.db.update('deals',{'carId':carId,'secondCarId':type=='مالچه/تبدیلی'?secondCarId:null,'firstCarValue':type=='مالچه/تبدیلی'?v1:null,'secondCarValue':type=='مالچه/تبدیلی'?v2:null,'cashDifference':type=='مالچه/تبدیلی'?cash:0,'type':type,'amount':a,'currency':currency,'date':date.text.trim(),'rate':r,'person':person.text,'commission':type=='خرید'?buyFee:type=='فروش'?sellFee:0,'buyCommission':buyFee,'sellCommission':sellFee,'repair':repairCost,'notes':notes.text},where:'id=?',whereArgs:[d['id']]);
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره اصلاحات'))
      ])));
  }
  Future<void> addCar() async {
    final name=TextEditingController(),plate=TextEditingController(),buy=TextEditingController(),buyCurrency=TextEditingController(text:'USD'),rate=TextEditingController(),notes=TextEditingController();
    String? photo; final picker=ImagePicker();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(title:const Text('ثبت موتر'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      field(name,'نام/مدل موتر'),field(plate,'نمبر پلیت'),field(buy,'قیمت خرید'),field(buyCurrency,'واحد پول خرید (AFN/USD/PKR)'),field(rate,'نرخ ارز خرید'),field(notes,'یادداشت'),
      OutlinedButton.icon(onPressed:()async{final x=await picker.pickImage(source:ImageSource.camera);if(x!=null)photo=await keepImage(x);},icon:const Icon(Icons.camera_alt),label:const Text('عکس با دوربین')),
      OutlinedButton.icon(onPressed:()async{final x=await picker.pickImage(source:ImageSource.gallery);if(x!=null)photo=await keepImage(x);},icon:const Icon(Icons.photo),label:const Text('انتخاب از گالری'))
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()async{
      final price=double.tryParse(buy.text), exchangeRate=double.tryParse(rate.text);
      if(name.text.trim().isEmpty || price==null || price<=0 || !['AFN','USD','PKR'].contains(buyCurrency.text.trim().toUpperCase()) || exchangeRate==null || exchangeRate<=0){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام موتر، قیمت خرید و نرخ ارز معتبر را وارد کنید.')));
        return;
      }
      await Store.db.insert('cars',{'name':name.text.trim(),'plate':plate.text.trim(),'buy':price,'buyDate':intl.DateFormat('yyyy-MM-dd').format(DateTime.now()),'buyRate':exchangeRate,'buyCurrency':buyCurrency.text.trim().toUpperCase(),'photo':photo,'notes':notes.text});
      if(ctx.mounted)Navigator.pop(ctx);await refresh();
    },child:const Text('ذخیره'))]));
  }
  Future<void> addDeal() async {
    final amount=TextEditingController(),date=TextEditingController(text:intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())),rate=TextEditingController(text:'1'),person=TextEditingController(),buyCommission=TextEditingController(text:'0'),sellCommission=TextEditingController(text:'0'),repair=TextEditingController(text:'0'),notes=TextEditingController();
    final firstValue=TextEditingController(),secondValue=TextEditingController(),cashDifference=TextEditingController(text:'0');
    String type='خرید',currency='AFN'; int? carId=cars.isEmpty?null:cars.first['id'],secondCarId;
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:const Text('ثبت معامله'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع معامله'),items:['خرید','فروش','مالچه/تبدیلی'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>type=v!)),
      if(cars.isNotEmpty) DropdownButtonFormField<int>(value:carId,decoration:const InputDecoration(labelText:'موتر'),items:cars.map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text(c['name']))).toList(),onChanged:(v)=>set(()=>carId=v)),
      if(type=='مالچه/تبدیلی' && cars.length>1) ...[
        DropdownButtonFormField<int>(value:secondCarId,decoration:const InputDecoration(labelText:'موتر دوم در تبادله'),items:cars.where((c)=>c['id']!=carId).map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text(c['name']))).toList(),onChanged:(v)=>set(()=>secondCarId=v)),
        field(firstValue,'ارزش موتر اول به افغانی'),
        field(secondValue,'ارزش موتر دوم به افغانی'),
        field(cashDifference,'تفاوت نقدی به افغانی؛ دریافتی مثبت، پرداختی منفی')
      ],
      field(date,'تاریخ و ساعت (YYYY-MM-DD HH:mm)'),field(amount,'مبلغ'),DropdownButtonFormField<String>(value:currency,decoration:const InputDecoration(labelText:'واحد پول'),items:['AFN','USD','PKR'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>currency=v!)),
      field(rate,'نرخ ارز همین معامله (هر واحد به افغانی)'),field(person,'طرف معامله'),field(buyCommission,'کمیشن خرید'),field(sellCommission,'کمیشن فروش'),field(repair,'مصارف ترمیم'),field(notes,'یادداشت')
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()async{
      final value=double.tryParse(amount.text), exchangeRate=double.tryParse(rate.text);
      final buyFee=double.tryParse(buyCommission.text),sellFee=double.tryParse(sellCommission.text),repairCost=double.tryParse(repair.text);
      final parsedDate=DateTime.tryParse(date.text.trim());
      final v1=double.tryParse(firstValue.text),v2=double.tryParse(secondValue.text),cash=double.tryParse(cashDifference.text);
      final exchangeInvalid=type=='مالچه/تبدیلی' && (cars.length<2 || secondCarId==null || secondCarId==carId || v1==null || v1<=0 || v2==null || v2<=0 || cash==null || ((v1-v2)-cash).abs()>0.01);
      if(carId==null || (type!='مالچه/تبدیلی' && (value==null || value<=0)) || exchangeRate==null || exchangeRate<=0 || parsedDate==null || buyFee==null || buyFee<0 || sellFee==null || sellFee<0 || repairCost==null || repairCost<0 || exchangeInvalid){
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(type=='مالچه/تبدیلی'?'توازن مالچه درست نیست: ارزش موتر اول منهای ارزش موتر دوم باید با پول خالص دریافتی برابر باشد.':'موتر، مبلغ، نرخ ارز، کمیشن و مصرف ترمیم را درست وارد کنید.')));
        return;
      }
      if(type=='مالچه/تبدیلی'){
        final outgoing= cars.firstWhere((x)=>x['id']==carId);
        final incoming= cars.firstWhere((x)=>x['id']==secondCarId);
        if(outgoing['status']=='exchanged' || incoming['status']=='exchanged'){
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('یکی از موترها قبلاً از موجودی خارج شده است.')));
          return;
        }
      }
      await Store.db.transaction((txn)async{
        await txn.insert('deals',{'carId':carId,'type':type,'amount':type=='مالچه/تبدیلی'?0:value,'currency':currency,'date':date.text.trim(),'rate':exchangeRate,'person':person.text.trim(),'commission':type=='خرید'?buyFee:type=='فروش'?sellFee:0,'buyCommission':buyFee,'sellCommission':sellFee,'repair':repairCost,'notes':notes.text,'secondCarId':type=='مالچه/تبدیلی'?secondCarId:null,'firstCarValue':type=='مالچه/تبدیلی'?v1:null,'secondCarValue':type=='مالچه/تبدیلی'?v2:null,'cashDifference':type=='مالچه/تبدیلی'?cash:0});
        if(type=='مالچه/تبدیلی'){
          final outgoingAfn=toAfn(v1,'AFN',1),incomingAfn=toAfn(v2,'AFN',1);
          MalchaAccounting.validate(outgoingCarId:carId!,incomingCarId:secondCarId!,outgoingValueAfn:outgoingAfn,incomingValueAfn:incomingAfn,cashNetAfn:cash!,receivableAfn:0);
          await txn.insert('malcha_transactions',{'outgoingCarId':carId,'incomingCarId':secondCarId,'tradeDate':date.text.trim(),'tradeRate':exchangeRate,'currency':currency,'outgoingValue':v1,'incomingValue':v2,'outgoingValueAfn':outgoingAfn,'incomingValueAfn':incomingAfn,'cashNetAfn':cash,'receivableAfn':0,'notes':notes.text,'status':'completed','createdAt':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())});
          await txn.update('cars',{'status':'exchanged'},where:'id=?',whereArgs:[carId]);
          await txn.update('cars',{'status':'inventory','buy':v2,'buyCurrency':'AFN','buyRate':1,'buyDate':date.text.trim()},where:'id=?',whereArgs:[secondCarId]);
        }
      });
      if(ctx.mounted)Navigator.pop(ctx);await refresh();
    },child:const Text('ذخیره'))])));
  }
  Future<void> recordPartnerMovement(Map<String,dynamic> partner) async {
    final amount=TextEditingController();
    final notes=TextEditingController();
    String kind='سرمایه';
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(
      title:Text('ثبت حرکت حساب: ${partner['name']}'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:kind,decoration:const InputDecoration(labelText:'نوع حرکت'),items:['سرمایه','برداشت','مفاد'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>set(()=>kind=v!)),
        field(amount,'مبلغ به افغانی'),field(notes,'توضیحات')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final value=double.tryParse(amount.text);
          if(value==null||value<=0){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ باید بیشتر از صفر باشد.')));
            return;
          }
          final column=kind=='سرمایه'?'capital':kind=='برداشت'?'withdrawn':'profit';
          await Store.db.transaction((txn)async{
            await txn.insert('partner_entries',{'partnerId':partner['id'],'kind':kind,'amount':value,'date':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),'notes':notes.text.trim()});
            await txn.rawUpdate('UPDATE partners SET $column = COALESCE($column,0) + ? WHERE id=?',[value,partner['id']]);
          });
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ثبت حرکت'))
      ]
    )));
  }
  Future<void> showPartnerHistory(Map<String,dynamic> partner) async {
    final entries=await Store.db.query('partner_entries',where:'partnerId=?',whereArgs:[partner['id']],orderBy:'id DESC');
    if(!mounted)return;
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:Text('تاریخچه حساب ${partner['name']}'),
      content:SizedBox(width:380,child:entries.isEmpty?const Text('هنوز حرکتی ثبت نشده است.'):ListView(shrinkWrap:true,children:entries.map((e)=>ListTile(
        dense:true,title:Text('${e['kind']} — ${e['amount']} AFN'),subtitle:Text('${e['date']}\n${e['notes']??''}')
      )).toList())),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن'))]
    ));
  }
  Future<void> editPartner(Map<String,dynamic> partner) async {
    final name=TextEditingController(text:'${partner['name']??''}');
    final capital=TextEditingController(text:'${partner['capital']??0}');
    final withdraw=TextEditingController(text:'${partner['withdrawn']??0}');
    final profit=TextEditingController(text:'${partner['profit']??0}');
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('اصلاح حساب شریک'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        field(name,'نام شریک'),field(capital,'سرمایه'),field(withdraw,'برداشت'),field(profit,'مفاد')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final c=double.tryParse(capital.text),w=double.tryParse(withdraw.text),p=double.tryParse(profit.text);
          if(name.text.trim().isEmpty||c==null||w==null||p==null||c<0||w<0||p<0){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('معلومات شریک و ارقام را درست وارد کنید.')));
            return;
          }
          final oldCapital=double.tryParse('${partner['capital']}')??0;
          final oldWithdraw=double.tryParse('${partner['withdrawn']}')??0;
          final oldProfit=double.tryParse('${partner['profit']}')??0;
          await Store.db.transaction((txn)async{
            Future<void> logAdjustment(String kind,double oldValue,double newValue) async {
              final delta=newValue-oldValue;
              if(delta.abs()<0.000001)return;
              await txn.insert('partner_entries',{
                'partnerId':partner['id'],
                'kind':'اصلاح $kind',
                'amount':delta.abs(),
                'date':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
                'notes':'تعدیل دستی حساب: ${delta>=0?'+':''}${delta.toStringAsFixed(2)} AFN'
              });
            }
            await logAdjustment('سرمایه',oldCapital,c);
            await logAdjustment('برداشت',oldWithdraw,w);
            await logAdjustment('مفاد',oldProfit,p);
            await txn.update('partners',{'name':name.text.trim(),'capital':c,'withdrawn':w,'profit':p},where:'id=?',whereArgs:[partner['id']]);
          });
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره اصلاحات'))
      ]
    ));
  }
  Future<void> addPartner() async {
    final name=TextEditingController(),capital=TextEditingController(),withdraw=TextEditingController(),profit=TextEditingController();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('ثبت شریک'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        field(name,'نام شریک'),field(capital,'سرمایه'),field(withdraw,'برداشت'),field(profit,'مفاد')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final c=double.tryParse(capital.text),w=double.tryParse(withdraw.text),p=double.tryParse(profit.text);
          if(name.text.trim().isEmpty||c==null||w==null||p==null||c<0||w<0||p<0){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام شریک و ارقام معتبر را وارد کنید.')));
            return;
          }
          await Store.db.transaction((txn)async{
            final id=await txn.insert('partners',{'name':name.text.trim(),'capital':c,'withdrawn':w,'profit':p});
            final now=intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
            for(final entry in <Map<String,dynamic>>[
              {'kind':'سرمایه اولیه','amount':c},
              {'kind':'برداشت اولیه','amount':w},
              {'kind':'مفاد اولیه','amount':p},
            ]){
              if((entry['amount'] as double)>0){
                await txn.insert('partner_entries',{'partnerId':id,'kind':entry['kind'],'amount':entry['amount'],'date':now,'notes':'ثبت هنگام ایجاد حساب شریک'});
              }
            }
          });
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره'))
      ]
    ));
  }
  Widget field(TextEditingController c,String label)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),child:TextField(controller:c,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),keyboardType:label.contains('نام')||label.contains('یادداشت')||label.contains('طرف')||label.contains('پلیت')?TextInputType.text:const TextInputType.numberWithOptions(decimal:true)));
}