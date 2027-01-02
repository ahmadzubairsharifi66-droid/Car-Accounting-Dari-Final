import 'dart:io';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'backup_service.dart';
import 'cashbox_service.dart';
import 'package:flutter/material.dart';
import 'accounting_math.dart';
import 'barter_accounting.dart';
import 'partner_accounting.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' as intl;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  runApp(const CarApp());
}

class Store {
  static late Database db;
  static Future<void> init() async {
    final dir = await getDatabasesPath();
    db = await openDatabase(p.join(dir, 'car_accounting_dari.db'), version: 12,
      onCreate: (d, v) async {
        await d.execute("CREATE TABLE cars(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, plate TEXT, buy REAL, buyDate TEXT, buyRate REAL, buyCurrency TEXT NOT NULL DEFAULT 'AFN', photo TEXT, notes TEXT)");
        await d.execute('''CREATE TABLE deals(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER, type TEXT, amount REAL, currency TEXT, date TEXT, rate REAL, person TEXT, commission REAL, repair REAL, notes TEXT, transport REAL NOT NULL DEFAULT 0, transportFrom TEXT NOT NULL DEFAULT '', transportTo TEXT NOT NULL DEFAULT '', transportProvider TEXT NOT NULL DEFAULT '', barterIncomingAmount REAL NOT NULL DEFAULT 0, barterIncomingCurrency TEXT NOT NULL DEFAULT 'AFN', barterIncomingRate REAL NOT NULL DEFAULT 1, barterSettlementStatus TEXT NOT NULL DEFAULT 'نقدی', barterCounterparty TEXT NOT NULL DEFAULT '', barterDueDate TEXT NOT NULL DEFAULT '', incomingCarId INTEGER)''');
        await d.execute('CREATE TABLE partners(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, capital REAL, withdrawn REAL, profit REAL)');
        await d.execute("CREATE TABLE partner_ledger(id INTEGER PRIMARY KEY AUTOINCREMENT, partnerId INTEGER NOT NULL, kind TEXT NOT NULL, amount REAL NOT NULL, date TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '')");
        await d.execute("CREATE TABLE car_acquisitions(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, dealId INTEGER, amount REAL NOT NULL, currency TEXT NOT NULL, rate REAL NOT NULL, amountAFN REAL NOT NULL, date TEXT NOT NULL, source TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '')");
        await d.execute('CREATE TABLE documents(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, dealId INTEGER, kind TEXT NOT NULL, path TEXT NOT NULL, createdAt TEXT NOT NULL, notes TEXT)');
        await d.execute("CREATE TABLE barter_settlements(id INTEGER PRIMARY KEY AUTOINCREMENT, dealId INTEGER NOT NULL, amountAFN REAL NOT NULL, direction TEXT NOT NULL DEFAULT '', date TEXT NOT NULL, method TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '')");
        await createCashboxTable(d);
      },
      onUpgrade: (d, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await d.execute('CREATE TABLE documents(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, kind TEXT NOT NULL, path TEXT NOT NULL, createdAt TEXT NOT NULL, notes TEXT)');
        }
        if (oldVersion < 3) {
          await d.execute('ALTER TABLE deals ADD COLUMN transport REAL NOT NULL DEFAULT 0');
          await d.execute("ALTER TABLE deals ADD COLUMN transportFrom TEXT NOT NULL DEFAULT ''");
          await d.execute("ALTER TABLE deals ADD COLUMN transportTo TEXT NOT NULL DEFAULT ''");
          await d.execute("ALTER TABLE deals ADD COLUMN transportProvider TEXT NOT NULL DEFAULT ''");
          await d.execute('ALTER TABLE deals ADD COLUMN barterIncomingAmount REAL NOT NULL DEFAULT 0');
          await d.execute("ALTER TABLE deals ADD COLUMN barterIncomingCurrency TEXT NOT NULL DEFAULT 'AFN'");
          await d.execute('ALTER TABLE deals ADD COLUMN barterIncomingRate REAL NOT NULL DEFAULT 1');
        }
        if (oldVersion < 4) {
          await d.execute("ALTER TABLE deals ADD COLUMN barterSettlementStatus TEXT NOT NULL DEFAULT 'نقدی'");
          await d.execute("ALTER TABLE deals ADD COLUMN barterCounterparty TEXT NOT NULL DEFAULT ''");
          await d.execute("ALTER TABLE deals ADD COLUMN barterDueDate TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 5) {
          await d.execute("CREATE TABLE barter_settlements(id INTEGER PRIMARY KEY AUTOINCREMENT, dealId INTEGER NOT NULL, amountAFN REAL NOT NULL, date TEXT NOT NULL, method TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '')");
        }
        if (oldVersion < 6) {
          await d.execute("ALTER TABLE barter_settlements ADD COLUMN direction TEXT NOT NULL DEFAULT ''");
          await d.execute("""
            UPDATE barter_settlements
            SET direction = CASE
              WHEN COALESCE((
                SELECT (COALESCE(deals.amount, 0) * COALESCE(deals.rate, 1)) -
                       (COALESCE(deals.barterIncomingAmount, 0) * COALESCE(deals.barterIncomingRate, 1))
                FROM deals WHERE deals.id = barter_settlements.dealId
              ), 0) >= 0 THEN 'دریافت'
              ELSE 'پرداخت'
            END
            WHERE direction = ''
          """);
        }
        if (oldVersion < 7) {
          await d.execute('ALTER TABLE deals ADD COLUMN incomingCarId INTEGER');
        }
        if (oldVersion < 8) {
          await d.execute("CREATE TABLE partner_ledger(id INTEGER PRIMARY KEY AUTOINCREMENT, partnerId INTEGER NOT NULL, kind TEXT NOT NULL, amount REAL NOT NULL, date TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '')");
          await d.execute("CREATE TABLE car_acquisitions(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, dealId INTEGER, amount REAL NOT NULL, currency TEXT NOT NULL, rate REAL NOT NULL, amountAFN REAL NOT NULL, date TEXT NOT NULL, source TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '')");
          await d.execute("INSERT INTO partner_ledger(partnerId,kind,amount,date,notes) SELECT id,'سرمایه',capital,datetime('now'),'انتقال از حساب قبلی' FROM partners WHERE COALESCE(capital,0)>0");
          await d.execute("INSERT INTO partner_ledger(partnerId,kind,amount,date,notes) SELECT id,'برداشت',withdrawn,datetime('now'),'انتقال از حساب قبلی' FROM partners WHERE COALESCE(withdrawn,0)>0");
          await d.execute("INSERT INTO partner_ledger(partnerId,kind,amount,date,notes) SELECT id,'تعدیل مفاد',profit,datetime('now'),'انتقال مفاد قبلی؛ مبلغ دستی و غیرتوزیع‌شده' FROM partners WHERE COALESCE(profit,0)<>0");
        }
        if (oldVersion < 9) {
          await d.execute("INSERT INTO car_acquisitions(carId,dealId,amount,currency,rate,amountAFN,date,source,notes) SELECT c.id,NULL,COALESCE(c.buy,0),'AFN',COALESCE(c.buyRate,1),COALESCE(c.buy,0)*COALESCE(c.buyRate,1),COALESCE(c.buyDate,datetime('now')),'انتقال سابقه قدیمی','انتقال خودکار از مشخصات موتر؛ واحد پول قدیمی به AFN فرض شده' FROM cars c WHERE NOT EXISTS(SELECT 1 FROM car_acquisitions a WHERE a.carId=c.id)");
        }
        if (oldVersion < 10) {
          await d.execute("ALTER TABLE cars ADD COLUMN buyCurrency TEXT NOT NULL DEFAULT 'AFN'");
        }
        if (oldVersion < 11) {
          await d.execute('ALTER TABLE documents ADD COLUMN dealId INTEGER');
        }
        if (oldVersion < 12) {
          await createCashboxTable(d);
        }
      });
  }
  static Future<String> persistImagePath(String sourcePath, String folder) async {
    final root = await getDatabasesPath();
    final targetDir = Directory(p.join(root, folder));
    await targetDir.create(recursive: true);
    final extension = p.extension(sourcePath).isEmpty ? '.jpg' : p.extension(sourcePath);
    final targetPath = p.join(
      targetDir.path,
      '${DateTime.now().microsecondsSinceEpoch}$extension',
    );
    final copied = await File(sourcePath).copy(targetPath);
    return copied.path;
  }

  static Future<List<Map<String,dynamic>>> rows(String table) => db.query(table, orderBy:'id DESC');
}

class CarApp extends StatelessWidget {
  const CarApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner:false, title:'حسابداری موترفروشی',
    theme:ThemeData(
      useMaterial3:true,
      colorScheme:ColorScheme.fromSeed(
        seedColor:const Color(0xff6D3FD1),
        brightness:Brightness.light,
        surface:const Color(0xffFFFFFF),
      ).copyWith(
        primary:const Color(0xff39206F),
        onPrimary:const Color(0xffFFFFFF),
        secondary:const Color(0xffE08B35),
        onSecondary:const Color(0xffFFFFFF),
        surface:const Color(0xffFFFFFF),
        onSurface:const Color(0xff243746),
        outline:const Color(0xffD8E1E7),
      ),
      scaffoldBackgroundColor:const Color(0xffF2EFF9),
      cardTheme:const CardThemeData(
        color:Color(0xffFFFFFF),
        elevation:1,
        shadowColor:Color(0x140F2B3D),
        margin:EdgeInsets.symmetric(vertical:6,horizontal:2),
        shape:RoundedRectangleBorder(
          borderRadius:BorderRadius.all(Radius.circular(16)),
          side:BorderSide(color:Color(0xffE4EBEF),width:0.7),
        ),
      ),
      appBarTheme:const AppBarTheme(
        backgroundColor:Color(0xff39206F),
        foregroundColor:Color(0xffFFFFFF),
        elevation:0,
        centerTitle:true,
      ),
      navigationBarTheme:const NavigationBarThemeData(
        backgroundColor:Color(0xffFFFFFF),
        indicatorColor:Color(0xffE9DFFF),
        elevation:2,
      ),
      floatingActionButtonTheme:const FloatingActionButtonThemeData(
        backgroundColor:Color(0xff6D3FD1),
        foregroundColor:Color(0xffFFFFFF),
      ),
      dialogTheme:const DialogThemeData(
        backgroundColor:Color(0xffFFFFFF),
        surfaceTintColor:Color(0xffFFFFFF),
        shape:RoundedRectangleBorder(
          borderRadius:BorderRadius.all(Radius.circular(20)),
        ),
      ),
      inputDecorationTheme:const InputDecorationTheme(
        filled:true,
        fillColor:Color(0xffF8FAFB),
        border:OutlineInputBorder(
          borderRadius:BorderRadius.all(Radius.circular(12)),
          borderSide:BorderSide(color:Color(0xffD8E1E7)),
        ),
        enabledBorder:OutlineInputBorder(
          borderRadius:BorderRadius.all(Radius.circular(12)),
          borderSide:BorderSide(color:Color(0xffD8E1E7)),
        ),
        focusedBorder:OutlineInputBorder(
          borderRadius:BorderRadius.all(Radius.circular(12)),
          borderSide:BorderSide(color:Color(0xff6D3FD1),width:1.8),
        ),
      ),
      fontFamily:'Arial',
    ),
    home:const Directionality(textDirection:TextDirection.rtl, child: Home()));
}

class Home extends StatefulWidget { const Home({super.key}); @override State<Home> createState()=>_HomeState(); }
class _HomeState extends State<Home> {
  int tab=0; List<Map<String,dynamic>> cars=[], deals=[], partners=[], partnerEntries=[], acquisitions=[], cashEntries=[];
  @override void initState(){super.initState(); refresh();}
  Future<void> refresh() async { cars=await Store.rows('cars'); deals=await Store.rows('deals'); partners=await Store.rows('partners'); partnerEntries=await Store.rows('partner_ledger'); acquisitions=await Store.rows('car_acquisitions'); cashEntries=await Store.rows('cash_ledger'); if(mounted)setState((){}); }
  @override Widget build(BuildContext context){
    final pages=[dashboard(),carPage(),dealPage(),partnerPage(),cashboxPage()];
    return Scaffold(appBar:AppBar(title:const Text('حسابداری موترفروشی'),centerTitle:true),
      body:pages[tab],
      floatingActionButton: tab==2 ? FloatingActionButton.extended(onPressed:addDeal,icon:const Icon(Icons.add),label:const Text('ثبت معامله')) : tab==3 ? FloatingActionButton.extended(onPressed:addPartner,icon:const Icon(Icons.add),label:const Text('شریک جدید')) : tab==4 ? FloatingActionButton.extended(onPressed:addCashEntry,icon:const Icon(Icons.add),label:const Text('ثبت دخل و خرج')) : null,
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [
        NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'خانه'),
        NavigationDestination(icon:Icon(Icons.directions_car),label:'موترها'),
        NavigationDestination(icon:Icon(Icons.receipt_long),label:'معاملات'),
        NavigationDestination(icon:Icon(Icons.people),label:'شرکا'),
        NavigationDestination(icon:Icon(Icons.account_balance_wallet),label:'صندوق پول')]));
  }
  Widget dashboard()=>RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
    Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xff39206F),Color(0xff7650C8),Color(0xffD17BCB)],begin:Alignment.topRight,end:Alignment.bottomLeft),borderRadius:BorderRadius.circular(22),boxShadow:const [BoxShadow(color:Color(0x332F185F),blurRadius:16,offset:Offset(0,7))]),child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('خوش آمدید',style:TextStyle(color:Colors.white70,fontSize:14)),SizedBox(height:6),Text('مدیریت هوشمند موترفروشی',style:TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.bold)),SizedBox(height:4),Text('تمام معاملات و حساب‌ها در یک نگاه',style:TextStyle(color:Colors.white70))])),
    const SizedBox(height:18),
    const Text('دسترسی سریع',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
    const SizedBox(height:10),
    GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,mainAxisSpacing:12,crossAxisSpacing:12,childAspectRatio:1.65,children:[
      _dashboardTile('خانه',Icons.home_rounded,Color(0xff6D3FD1),()=>setState(()=>tab=0)),
      _dashboardTile('موترها',Icons.directions_car_filled_rounded,Color(0xff087F8C),()=>setState(()=>tab=1)),
      _dashboardTile('معاملات',Icons.receipt_long_rounded,Color(0xffD47A24),()=>setState(()=>tab=2)),
      _dashboardTile('شرکا',Icons.groups_rounded,Color(0xffC34F83),()=>setState(()=>tab=3)),
      _dashboardTile('صندوق پول',Icons.account_balance_wallet_rounded,Color(0xff287A68),()=>setState(()=>tab=4)),
    ]),
    const SizedBox(height:18),
    const Text('خلاصه حساب',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
    Wrap(spacing:8,runSpacing:8,children:[
      OutlinedButton.icon(onPressed:exportBackup,icon:const Icon(Icons.backup),label:const Text('پشتیبان‌گیری')),
      OutlinedButton.icon(onPressed:importBackup,icon:const Icon(Icons.restore),label:const Text('بازیابی اطلاعات')),
    ]),
    Row(children:[metric('تعداد موترها',cars.length.toString(),Icons.directions_car),metric('تعداد معاملات',deals.length.toString(),Icons.receipt)]),
    Row(children:[metric('سرمایه شرکا',sum('capital').toStringAsFixed(0),Icons.account_balance),metric('برداشت شرکا',sum('withdrawn').toStringAsFixed(0),Icons.payments)]),
    const SizedBox(height:18),const Text('آخرین معاملات',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    ...deals.take(8).map((d)=>ListTile(leading:const Icon(Icons.receipt),title:Text('${d['type']} - ${d['amount']} ${d['currency']}'),subtitle:Text('${d['date']} | نرخ: ${d['rate']}')))
  ]));
  Widget _dashboardTile(String label,IconData icon,Color color,VoidCallback onTap)=>Material(color:color,borderRadius:BorderRadius.circular(18),elevation:4,shadowColor:color.withOpacity(.28),child:InkWell(borderRadius:BorderRadius.circular(18),onTap:onTap,child:Padding(padding:const EdgeInsets.symmetric(horizontal:14,vertical:12),child:Row(children:[Container(width:42,height:42,decoration:BoxDecoration(color:Colors.white.withOpacity(.20),borderRadius:BorderRadius.circular(13)),child:Icon(icon,color:Colors.white,size:25)),const SizedBox(width:10),Expanded(child:Text(label,style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.bold))),const Icon(Icons.arrow_back_ios_new,color:Colors.white70,size:14)]))));
    double sum(String key)=>partners.fold(0.0,(a,b)=>a+(double.tryParse('${b[key]}')??0));
  double partnerBalance(Map<String,dynamic> p)=>(double.tryParse('${p['capital']}')??0)+(double.tryParse('${p['profit']}')??0)-(double.tryParse('${p['withdrawn']}')??0);
  String partnerBalanceLabel(Map<String,dynamic> p){final b=partnerBalance(p);return b<0?'بدهی شریک به حساب: ${b.abs().toStringAsFixed(2)}':'مانده سهم شریک: ${b.toStringAsFixed(2)}';}
  Widget metric(String label,String value,IconData icon)=>Expanded(child:Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[Icon(icon,size:28),Text(value,style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),Text(label)]))));
  Widget carPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:cars.map((c)=>Card(child:ListTile(
     leading:(c['photo'] is String && (c['photo'] as String).isNotEmpty && File(c['photo']).existsSync())
       ? ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.file(File(c['photo']),width:54,height:54,fit:BoxFit.cover))
       : const CircleAvatar(child:Icon(Icons.directions_car)),
     title:Text('${c['name']??'موتر'} | شناسه #${c['id']}'),
     subtitle:Text('پلیت: ${c['plate']??'-'} | خرید: ${c['buy']??0} ${c['buyCurrency']??'AFN'}'),
     onTap:()=>showCar(c),
     trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('cars',c['id']))
   ))).toList()));
  Widget dealPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:deals.map((d)=>Card(child:ListTile(leading:const Icon(Icons.receipt_long),title:Text('${d['type']} - ${d['amount']} ${d['currency']}'),subtitle:Text('${d['date']} | نرخ ${d['rate']} | کمیشن ${d['commission']}'),onTap:()=>showDeal(d),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('deals',d['id']))))).toList()));
  Widget partnerPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:partners.map((x)=>Card(child:ListTile(leading:const Icon(Icons.person),title:Text(x['name']),subtitle:Text('سرمایه: ${x['capital']} | برداشت: ${x['withdrawn']} | مفاد: ${x['profit']}\\n${partnerBalanceLabel(x)}'),onTap:()=>showPartnerLedger(x),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('partners',x['id']))))).toList()));
  Future<void> delete(String table,int id) async {
    final label=table=='cars'?'موتر':table=='deals'?'معامله':'شریک';
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('تأیید حذف'),
      content:Text('آیا مطمئن هستید که این $label حذف شود؟ این کار قابل برگشت نیست.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف')),
      ],
    ));
    if(confirmed!=true)return;
    if(table=='cars'){
      final linked=await Store.db.query('deals',columns:['id'],where:'carId=? OR incomingCarId=?',whereArgs:[id,id],limit:1);
      if(linked.isNotEmpty){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('این موتر معامله ثبت‌شده دارد؛ برای حفظ سابقه مالی، ابتدا معاملات وابسته را بررسی و حذف کنید.')));
        return;
      }
    }
    if(table=='deals'){
      final settlements=await Store.db.query('barter_settlements',columns:['id'],where:'dealId=?',whereArgs:[id],limit:1);
      if(settlements.isNotEmpty){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('این معامله تسویه مالی دارد؛ حذف مستقیم مجاز نیست تا سابقه پرداخت/دریافت و حساب طرف معامله از بین نرود.')));
        return;
      }
      final linked=await Store.db.query('deals',where:'id=?',whereArgs:[id],limit:1);
      if(linked.isNotEmpty && linked.first['incomingCarId']!=null){
        final incomingId=linked.first['incomingCarId'] as int;
        final prior=await Store.db.query('car_acquisitions',columns:['id'],where:'carId=? AND (dealId IS NULL OR dealId!=?)',whereArgs:[incomingId,id],limit:1);
        if(prior.isEmpty){
          if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('سابقه خرید قبلی موتر دریافتی موجود نیست؛ پیش از حذف مالچه، قیمت پایه موتر را ثبت و تطبیق کنید.')));
          return;
        }
      }
    }
    final filesToRemove=<String>[];
    if(table=='deals'){
      final dealDocs=await Store.db.query('documents',columns:['path'],where:'dealId=?',whereArgs:[id]);
      for(final row in dealDocs){final path=row['path'];if(path is String && path.isNotEmpty)filesToRemove.add(path);}
    }
    if(table=='cars'){
      final carRows=await Store.db.query('cars',columns:['photo'],where:'id=?',whereArgs:[id],limit:1);
      if(carRows.isNotEmpty && carRows.first['photo'] is String && (carRows.first['photo'] as String).isNotEmpty){
        filesToRemove.add(carRows.first['photo'] as String);
      }
      final documentRows=await Store.db.query('documents',columns:['path'],where:'carId=?',whereArgs:[id]);
      for(final row in documentRows){
        final path=row['path'];
        if(path is String && path.isNotEmpty) filesToRemove.add(path);
      }
    }
    await Store.db.transaction((txn) async {
      if(table=='deals'){
        await txn.delete('documents',where:'dealId=?',whereArgs:[id]);
        final linkedDeal=await txn.query('deals',where:'id=?',whereArgs:[id],limit:1);
        if(linkedDeal.isNotEmpty){
          final outgoing=linkedDeal.first['carId'] as int?;
          final incoming=linkedDeal.first['incomingCarId'] as int?;
          await txn.delete('car_acquisitions',where:'dealId=?',whereArgs:[id]);
          Future<void> syncCarPurchaseBase(int carId) async {
            final previous=await txn.query(
              'car_acquisitions',
              where:'carId=?',
              whereArgs:[carId],
              orderBy:'date DESC,id DESC',
              limit:1,
            );
            if(previous.isNotEmpty){
              final p=previous.first;
              await txn.update('cars',{
                'buy':p['amount'],
                'buyRate':p['rate'],
                'buyCurrency':p['currency'],
                'buyDate':p['date'],
              },where:'id=?',whereArgs:[carId]);
            }else{
              await txn.update('cars',{
                'buy':0,
                'buyRate':1,
                'buyCurrency':'AFN',
                'buyDate':'',
              },where:'id=?',whereArgs:[carId]);
            }
          }
          if(outgoing!=null) await syncCarPurchaseBase(outgoing);
          if(incoming!=null && incoming!=outgoing) await syncCarPurchaseBase(incoming);
        }
        await txn.delete('barter_settlements',where:'dealId=?',whereArgs:[id]);
        await txn.delete('cash_ledger',where:"sourceType='deal' AND sourceId=?",whereArgs:[id]);
      } else if(table=='cars'){
        await txn.delete('documents',where:'carId=?',whereArgs:[id]);
        await txn.delete('car_acquisitions',where:'carId=?',whereArgs:[id]);
      } else if(table=='partners'){
        await txn.delete('partner_ledger',where:'partnerId=?',whereArgs:[id]);
      }
      await txn.delete(table,where:'id=?',whereArgs:[id]);
    });
    for(final path in filesToRemove.toSet()){
      try{
        final file=File(path);
        if(await file.exists()) await file.delete();
      }catch(_){
        // Database deletion is complete; an inaccessible old image must not block refresh.
      }
    }
    await refresh();
  }
  double carRealizedProfit(Map<String,dynamic> car) =>
      calculateRealizedCarProfit(car:car,deals:deals,acquisitions:acquisitions);

  Future<void> showCar(Map<String,dynamic> c) async {
    final docs = await Store.db.query('documents', where:'carId=?', whereArgs:[c['id']], orderBy:'id DESC');
    final history = await Store.db.query('deals',where:'carId=? OR incomingCarId=?',whereArgs:[c['id'],c['id']],orderBy:'date DESC');
    if (!mounted) return;
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:Text(c['name'] ?? 'موتر'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(c['photo'] != null && File(c['photo']).existsSync()) Image.file(File(c['photo']),height:150,fit:BoxFit.cover),
        Text('پلیت: ${c['plate']}\nقیمت خرید: ${c['buy']} ${c['buyCurrency'] ?? 'AFN'}\nتاریخ خرید: ${c['buyDate']}\nنرخ تبدیل به افغانی: ${c['buyRate']}\nسود/زیان تحقق‌یافته (افغانی): ${carRealizedProfit(c).toStringAsFixed(2)}\nیادداشت: ${c['notes']}'),
        const SizedBox(height:12),const Text('تاریخچه معاملات و مالچه',style:TextStyle(fontWeight:FontWeight.bold)),
        ...history.map((d){final outgoing=d['carId']==c['id'];return ListTile(dense:true,leading:Icon(d['type']=='مالچه/تبدیلی'?Icons.swap_horiz:Icons.receipt_long),title:Text('${d['type']} | ${outgoing?'موتر واگذار‌شده':'موتر دریافتی'}'),subtitle:Text('${d['date']} | مبلغ: ${outgoing?d['amount']:d['barterIncomingAmount']} ${outgoing?d['currency']:d['barterIncomingCurrency'] ?? 'AFN'}'),onTap:()=>showDeal(d));}),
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
          final savedPath=await Store.persistImagePath(x.path,'car_documents');
          await Store.db.insert('documents',{'carId':c['id'],'kind':kind,'path':savedPath,'createdAt':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),'notes':''});
          if(ctx.mounted)Navigator.pop(ctx);
          await showCar(c);
        },icon:const Icon(Icons.add_a_photo),label:const Text('افزودن سند خرید یا فروش')),
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن')),
        FilledButton.icon(onPressed:()async{Navigator.pop(ctx);await editCar(c);},icon:const Icon(Icons.edit),label:const Text('ویرایش مشخصات'))
      ]
    ));
  }
  Future<void> editCar(Map<String,dynamic> car) async {
    final name=TextEditingController(text:'${car['name'] ?? ''}');
    final plate=TextEditingController(text:'${car['plate'] ?? ''}');
    final buy=TextEditingController(text:'${car['buy'] ?? 0}');
    final rate=TextEditingController(text:'${car['buyRate'] ?? 1}');
    String buyCurrency='${car['buyCurrency'] ?? 'AFN'}';
    final notes=TextEditingController(text:'${car['notes'] ?? ''}');
    final buyDate=TextEditingController(text:'${car['buyDate'] ?? intl.DateFormat('yyyy-MM-dd').format(DateTime.now())}');
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('ویرایش مشخصات موتر'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        field(name,'نام/مدل موتر'),field(plate,'نمبر پلیت'),field(buy,'قیمت خرید'),
        DropdownButtonFormField<String>(value:buyCurrency,decoration:const InputDecoration(labelText:'واحد پول خرید'),items:const ['AFN','USD','PKR'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v){if(v!=null)buyCurrency=v;}),
        field(rate,'نرخ تبدیل به افغانی'),field(buyDate,'تاریخ خرید (YYYY-MM-DD)'),field(notes,'یادداشت')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final price=double.tryParse(buy.text),exchange=double.tryParse(rate.text);
          if(name.text.trim().isEmpty||price==null||price<0||
              (buyCurrency!='AFN'&&(exchange==null||!exchange.isFinite||exchange<=0))||
              DateTime.tryParse(buyDate.text.trim())==null){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام، قیمت و نرخ معتبر را وارد کنید؛ برای افغانی نرخ لازم نیست')));return;
          }
          final effectiveRate=buyCurrency=='AFN'?1.0:exchange!;
          await Store.db.transaction((txn)async{
             await txn.update('cars',{'name':name.text.trim(),'plate':plate.text.trim(),'buy':price,'buyRate':effectiveRate,'buyCurrency':buyCurrency,'buyDate':buyDate.text.trim(),'notes':notes.text},where:'id=?',whereArgs:[car['id']]);
             final latest=await txn.query('car_acquisitions',where:'carId=? AND dealId IS NULL',whereArgs:[car['id']],orderBy:'date DESC,id DESC',limit:1);
             if(latest.isNotEmpty){await txn.update('car_acquisitions',{'amount':price,'currency':buyCurrency,'rate':effectiveRate,'amountAFN':price*effectiveRate,'date':buyDate.text.trim()},where:'id=?',whereArgs:[latest.first['id']]);}
             else{await txn.insert('car_acquisitions',{'carId':car['id'],'dealId':null,'amount':price,'currency':buyCurrency,'rate':effectiveRate,'amountAFN':price*effectiveRate,'date':buyDate.text.trim(),'source':'اصلاح مشخصات موتر','notes':'ثبت خودکار سابقه قیمت خرید'});}
           });
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره اصلاحات'))
      ]
    ));
  }
  Future<void> showDeal(Map<String,dynamic> d) async {
    String outgoingCarName='نامشخص', incomingCarName='ثبت نشده';
    final outgoingCarRows=await Store.db.query('cars',where:'id=?',whereArgs:[d['carId']],limit:1);
    if(outgoingCarRows.isNotEmpty) outgoingCarName='${outgoingCarRows.first['name']} | ${outgoingCarRows.first['plate'] ?? '-'}';
    if(d['incomingCarId']!=null){
      final incomingCarRows=await Store.db.query('cars',where:'id=?',whereArgs:[d['incomingCarId']],limit:1);
      if(incomingCarRows.isNotEmpty) incomingCarName='${incomingCarRows.first['name']} | ${incomingCarRows.first['plate'] ?? '-'}';
    }
    final dealDocuments=await Store.db.query('documents',where:'dealId=?',whereArgs:[d['id']],orderBy:'id DESC');
    final settlements=d['type']=='مالچه/تبدیلی'
        ? await Store.db.query('barter_settlements',where:'dealId=?',whereArgs:[d['id']],orderBy:'id ASC')
        : <Map<String,dynamic>>[];
    final outgoingAFN=(double.tryParse('${d['amount']}')??0)*(double.tryParse('${d['rate']}')??1);
    final incomingAFN=(double.tryParse('${d['barterIncomingAmount']}')??0)*(double.tryParse('${d['barterIncomingRate']}')??1);
    final settlementSummary=calculateBarterSettlementSummary(
      outgoingAFN:outgoingAFN,
      incomingAFN:incomingAFN,
      settlements:settlements,
    );
    final barterDifference=settlementSummary.differenceAFN;
    final barterDifferenceLabel=settlementSummary.direction=='دریافت'
        ?'طرف معامله باید به ما بپردازد'
        :settlementSummary.direction=='پرداخت'
            ?'ما باید به طرف معامله بپردازیم'
            :'تفاوت نقدی ندارد';
    final settled=settlementSummary.settledAFN;
    final remaining=settlementSummary.remainingAFN;

    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:Text(d['type'] ?? 'معامله'),
      content:SingleChildScrollView(child:Text(
        'موتر واگذار‌شده: $outgoingCarName\n'
        'موتر دریافتی: $incomingCarName\n'
        'مبلغ موتر واگذار‌شده: ${d['amount']} ${d['currency']}\n'
        'ارزش موتر دریافتی در مالچه: ${d['barterIncomingAmount'] ?? 0} ${d['barterIncomingCurrency'] ?? 'AFN'}\n'
        'نرخ موتر واگذار‌شده: ${d['rate']}\n'
        'نرخ موتر دریافتی: ${d['barterIncomingRate'] ?? 1}\n'
        'تفاوت محاسبه‌شده به افغانی: ${barterDifference.toStringAsFixed(2)}\n'
        '${barterDifferenceLabel}\n'
        'وضعیت ثبت‌شده: ${d['barterSettlementStatus'] ?? 'نقدی'}\n'
        'طرف پرداخت/دریافت تفاوت: ${d['barterCounterparty'] ?? '-'}\n'
        'تاریخ وعده پرداخت: ${d['barterDueDate'] ?? '-'}\n'
        'تاریخ: ${d['date']}\nطرف معامله: ${d['person']}\n'
        'مجموع تسویه‌شده: ${settled.toStringAsFixed(2)} افغانی\n'
        'باقی‌مانده: ${remaining.toStringAsFixed(2)} افغانی\n'
        'سوابق تسویه: ${settlements.length} مورد\n'
        +settlements.map((x)=>'  • ${x['date']} | ${x['direction'] == 'دریافت' ? 'دریافت' : x['direction'] == 'پرداخت' ? 'پرداخت' : 'جهت نامشخص'} | ${x['amountAFN']} افغانی | ${x['method']} | ${x['notes']}\n').join()
        +'کمیشن: ${d['commission']}\nترمیم: ${d['repair']}\n'
        'مصارف انتقال: ${d['transport'] ?? 0}\n'
        'مبدأ انتقال: ${d['transportFrom'] ?? '-'}\n'
        'مقصد انتقال: ${d['transportTo'] ?? '-'}\n'
        'انتقال‌دهنده: ${d['transportProvider'] ?? '-'}\nیادداشت: ${d['notes']} \\nاسناد ضمیمه: ${dealDocuments.map((doc)=>doc['kind']).join('، ')}')),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن')),
        if(d['type']=='مالچه/تبدیلی' && remaining>0.009)
          FilledButton.icon(onPressed:()async{Navigator.pop(ctx);await recordBarterSettlement(d,remaining);},icon:const Icon(Icons.payments),label:const Text('ثبت پرداخت/دریافت')),
        if(settlements.isEmpty || d['type']!='مالچه/تبدیلی')
          FilledButton.icon(onPressed:()async{Navigator.pop(ctx);await editDeal(d);},icon:const Icon(Icons.edit),label:const Text('ویرایش معامله'))
      ]));
  }
  Future<void> recordBarterSettlement(Map<String,dynamic> deal,double remaining) async {
    final amount=TextEditingController(text:remaining.toStringAsFixed(2));
    final notes=TextEditingController();
    String method='نقدی';
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(
      title:const Text('ثبت تسویه تفاوت مالچه'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('باقی‌مانده: ${remaining.toStringAsFixed(2)} افغانی'),
        field(amount,'مبلغ این پرداخت/دریافت به افغانی'),
        DropdownButtonFormField<String>(value:method,decoration:const InputDecoration(labelText:'روش تسویه'),items:['نقدی','حواله/بانکی','تهاتر دیگر'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v)=>set(()=>method=v!)),
        field(notes,'یادداشت/رسید')
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final value=double.tryParse(amount.text);
          if(value==null||value<=0||value>remaining+0.009){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ باید بیشتر از صفر و از باقی‌مانده بیشتر نباشد')));return;
          }
          final outgoing=(double.tryParse('${deal['amount']}')??0)*(double.tryParse('${deal['rate']}')??1);
          final incoming=(double.tryParse('${deal['barterIncomingAmount']}')??0)*(double.tryParse('${deal['barterIncomingRate']}')??1);
          final direction=barterDirection(outgoing-incoming);
          final existing=await Store.db.query('barter_settlements',where:'dealId=?',whereArgs:[deal['id']]);
          final currentRemaining=calculateBarterSettlementSummary(
            outgoingAFN:outgoing,
            incomingAFN:incoming,
            settlements:existing,
          ).remainingAFN;
          if(value>currentRemaining+0.009){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('این مبلغ از باقی‌مانده فعلی بیشتر است؛ دوباره بررسی کنید')));return;
          }
          await Store.db.transaction((txn) async {
            await txn.insert('barter_settlements',{
              'dealId':deal['id'],'amountAFN':value,'direction':direction,
              'date':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
              'method':method,'notes':notes.text
            });
            if(method=='نقدی') {
              await txn.insert('cash_ledger',{
                'direction':direction=='دریافت'?'دخل':'خرج',
                'amount':value,'currency':'AFN',
                'date':intl.DateFormat('yyyy-MM-dd').format(DateTime.now()),
                'category':'تسویه نقدی تفاوت مالچه',
                'sourceType':'deal','sourceId':deal['id'],
                'notes':notes.text
              });
            }
          });
          if(ctx.mounted)Navigator.pop(ctx);
          await showDeal(deal);
        },child:const Text('ثبت تسویه'))
      ]
    )));
  }
  Future<void> editDeal(Map<String,dynamic> d) async {
    final amount=TextEditingController(text:'${d['amount']}');
    final rate=TextEditingController(text:'${d['rate']}');
    final person=TextEditingController(text:d['person'] ?? '');
    final commission=TextEditingController(text:'${d['commission'] ?? 0}');
    final repair=TextEditingController(text:'${d['repair'] ?? 0}');
    final transport=TextEditingController(text:'${d['transport'] ?? 0}');
    final transportFrom=TextEditingController(text:d['transportFrom'] ?? '');
    final transportTo=TextEditingController(text:d['transportTo'] ?? '');
    final transportProvider=TextEditingController(text:d['transportProvider'] ?? '');
    final incomingAmount=TextEditingController(text:'${d['barterIncomingAmount'] ?? 0}');
    final incomingRate=TextEditingController(text:'${d['barterIncomingRate'] ?? 1}');
    final barterCounterparty=TextEditingController(text:d['barterCounterparty'] ?? '');
    final barterDueDate=TextEditingController(text:d['barterDueDate'] ?? '');
    String settlementStatus=d['barterSettlementStatus'] ?? 'نقدی';
    final notes=TextEditingController(text:d['notes'] ?? '');
    final dealDate=TextEditingController(text:'${d['date'] ?? intl.DateFormat('yyyy-MM-dd').format(DateTime.now())}');
    String type=d['type'] ?? 'خرید',currency=d['currency'] ?? 'AFN',incomingCurrency=d['barterIncomingCurrency'] ?? 'AFN';
    int? incomingCarId=d['incomingCarId'] as int?;
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(
      title:const Text('اصلاح معامله'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع معامله'),items:['خرید','فروش','مالچه/تبدیلی'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>type=v!)),
        field(amount,'ارزش موتر واگذار‌شده'),
        DropdownButtonFormField<String>(value:currency,decoration:const InputDecoration(labelText:'واحد پول موتر واگذار‌شده'),items:['AFN','USD','PKR'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>currency=v!)),
        field(rate,'نرخ ارز موتر واگذار‌شده'),
        if(type=='مالچه/تبدیلی') ...[
          DropdownButtonFormField<int>(value:incomingCarId,decoration:const InputDecoration(labelText:'موتر دریافتی (سابقه مستقل)'),items:cars.where((c)=>c['id']!=d['carId']).map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text('${c['name']} | ${c['plate'] ?? '-'}'))).toList(),onChanged:(v)=>set(()=>incomingCarId=v)),
          field(incomingAmount,'ارزش موتر دریافتی'),
          DropdownButtonFormField<String>(value:incomingCurrency,decoration:const InputDecoration(labelText:'واحد پول موتر دریافتی'),items:['AFN','USD','PKR'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>incomingCurrency=v!)),
          field(incomingRate,'نرخ ارز موتر دریافتی'),
          DropdownButtonFormField<String>(value:settlementStatus,decoration:const InputDecoration(labelText:'وضعیت تفاوت نقدی مالچه'),items:['نقدی','باقی‌مانده'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>settlementStatus=v!)),
          field(barterCounterparty,'شخص پرداخت‌کننده/گیرنده تفاوت'),field(barterDueDate,'تاریخ وعده پرداخت (اختیاری)')
        ],
        field(dealDate,'تاریخ معامله (YYYY-MM-DD)'),field(person,'طرف معامله'),field(commission,'کمیشن خرید/فروش'),field(repair,'مصارف ترمیم'),
        field(transport,'مصارف انتقال'),field(transportFrom,'مبدأ انتقال (ولایت/شهر)'),
        field(transportTo,'مقصد انتقال'),field(transportProvider,'راننده/شرکت انتقال'),field(notes,'یادداشت')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final a=double.tryParse(amount.text),r=double.tryParse(rate.text);
          final ia=double.tryParse(incomingAmount.text),ir=double.tryParse(incomingRate.text);
          final tr=double.tryParse(transport.text),co=double.tryParse(commission.text),re=double.tryParse(repair.text);
          if(a==null||a<=0||(currency!='AFN'&&(r==null||!r.isFinite||r<=0))||ia==null||ia<0||(incomingCurrency!='AFN'&&(ir==null||!ir.isFinite||ir<=0))||tr==null||tr<0||co==null||co<0||re==null||re<0||DateTime.tryParse(dealDate.text.trim())==null){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ، نرخ یا مصارف معتبر نیست')));return;
          }
          if(type=='مالچه/تبدیلی' && (incomingCarId==null || incomingCarId==d['carId'])){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای مالچه دو موتر ثبت‌شده و متفاوت را انتخاب کنید')));return;
          }
          if(type=='مالچه/تبدیلی' && ia<=0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('ارزش موتر دریافتی را وارد کنید')));return;}
          if(type=='مالچه/تبدیلی' && settlementStatus=='باقی‌مانده' && barterCounterparty.text.trim().isEmpty){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای تفاوت باقی‌مانده، طرف حساب را مشخص کنید')));return;
          }
          final existingSettlements=await Store.db.query('barter_settlements',where:'dealId=?',whereArgs:[d['id']]);
          if(existingSettlements.isNotEmpty){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('این مالچه تسویه ثبت‌شده دارد؛ برای جلوگیری از تغییر مانده حساب، ابتدا سوابق تسویه را بررسی کنید')));return;
          }
          final oldIncomingId=d['incomingCarId'] as int?;
          if(oldIncomingId!=null){
            final prior=await Store.db.query('car_acquisitions',columns:['id'],where:'carId=? AND (dealId IS NULL OR dealId!=?)',whereArgs:[oldIncomingId,d['id']],limit:1);
            if(prior.isEmpty){
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('سابقه خرید پایه موتر دریافتی موجود نیست؛ پیش از اصلاح مالچه، قیمت پایه را ثبت و تطبیق کنید')));return;
            }
          }
          final effectiveRate=currency=='AFN'?1.0:r!;
          final effectiveIncomingRate=incomingCurrency=='AFN'?1.0:ir!;
          await Store.db.transaction((txn)async{
            await txn.update('deals',{
            'type':type,'amount':a,'currency':currency,'rate':effectiveRate,'date':dealDate.text.trim(),'person':person.text,
            'commission':co,'repair':re,'transport':tr,'transportFrom':transportFrom.text,
            'transportTo':transportTo.text,'transportProvider':transportProvider.text,
            'incomingCarId':type=='مالچه/تبدیلی'?incomingCarId:null,
            'barterIncomingAmount':type=='مالچه/تبدیلی'?ia:0,
            'barterIncomingCurrency':incomingCurrency,'barterIncomingRate':effectiveIncomingRate,
            'barterSettlementStatus':type=='مالچه/تبدیلی'?settlementStatus:'نقدی',
            'barterCounterparty':type=='مالچه/تبدیلی'?barterCounterparty.text:'',
            'barterDueDate':type=='مالچه/تبدیلی'?barterDueDate.text:'','notes':notes.text
            },where:'id=?',whereArgs:[d['id']]);
            await txn.delete('cash_ledger',where:"sourceType='deal' AND sourceId=?",whereArgs:[d['id']]);
            if(type=='خرید') {
              await txn.insert('cash_ledger',{'direction':'خرج','amount':a+co+re+tr,'currency':currency,'date':dealDate.text.trim(),'category':'پرداخت خرید موتر و مصارف','sourceType':'deal','sourceId':d['id'],'notes':'اصلاح معامله خرید موتر #${d['carId']}'});
            } else if(type=='فروش') {
              await txn.insert('cash_ledger',{'direction':'دخل','amount':a,'currency':currency,'date':dealDate.text.trim(),'category':'دریافت فروش موتر','sourceType':'deal','sourceId':d['id']});
              if(co>0) await txn.insert('cash_ledger',{'direction':'خرج','amount':co,'currency':currency,'date':dealDate.text.trim(),'category':'کمیشن فروش','sourceType':'deal','sourceId':d['id']});
              if(re>0) await txn.insert('cash_ledger',{'direction':'خرج','amount':re,'currency':currency,'date':dealDate.text.trim(),'category':'ترمیم موتر','sourceType':'deal','sourceId':d['id']});
              if(tr>0) await txn.insert('cash_ledger',{'direction':'خرج','amount':tr,'currency':currency,'date':dealDate.text.trim(),'category':'انتقال موتر','sourceType':'deal','sourceId':d['id']});
            } else if(type=='مالچه/تبدیلی' && settlementStatus=='نقدی') {
              final difference=(a*effectiveRate)-(ia*effectiveIncomingRate);
              if(difference.abs()>0.009) await txn.insert('cash_ledger',{'direction':difference>0?'دخل':'خرج','amount':difference.abs()/effectiveRate,'currency':currency,'date':dealDate.text.trim(),'category':'تصفیه نقدی تفاوت مالچه','sourceType':'deal','sourceId':d['id']});
            }
            final oldIncoming=d['incomingCarId'] as int?;
            await txn.delete('car_acquisitions',where:'dealId=?',whereArgs:[d['id']]);
            final previousOutgoing=await txn.query('car_acquisitions',where:'carId=?',whereArgs:[d['carId']],orderBy:'date DESC,id DESC',limit:1);
            if(previousOutgoing.isNotEmpty){
              final p=previousOutgoing.first;
              await txn.update('cars',{'buy':p['amount'],'buyRate':p['rate'],'buyCurrency':p['currency'],'buyDate':p['date']},where:'id=?',whereArgs:[d['carId']]);
            }else{
              await txn.update('cars',{'buy':0,'buyRate':1,'buyCurrency':'AFN','buyDate':''},where:'id=?',whereArgs:[d['carId']]);
            }
            if(oldIncoming!=null){
              final prior=await txn.query('car_acquisitions',where:'carId=?',whereArgs:[oldIncoming],orderBy:'date DESC,id DESC',limit:1);
              if(prior.isNotEmpty){
                final p=prior.first;
                await txn.update('cars',{'buy':p['amount'],'buyRate':p['rate'],'buyCurrency':p['currency'],'buyDate':p['date']},where:'id=?',whereArgs:[oldIncoming]);
              }
            }
            if(type=='مالچه/تبدیلی' && incomingCarId!=null){
              await txn.insert('car_acquisitions',{'carId':incomingCarId,'dealId':d['id'],'amount':ia,'currency':incomingCurrency,'rate':effectiveIncomingRate,'amountAFN':ia*effectiveIncomingRate,'date':dealDate.text.trim(),'source':'مالچه/تبدیلی','notes':'ارزش موتر دریافتی در معامله #${d['id']}'});
              final latestIncoming=await txn.query('car_acquisitions',where:'carId=?',whereArgs:[incomingCarId],orderBy:'date DESC,id DESC',limit:1);
              if(latestIncoming.isNotEmpty){
                final latest=latestIncoming.first;
                await txn.update('cars',{'buy':latest['amount'],'buyRate':latest['rate'],'buyCurrency':latest['currency'],'buyDate':latest['date']},where:'id=?',whereArgs:[incomingCarId]);
              }
            }
            if(type=='خرید'){
              final totalPurchaseCostAFN=(a+co+re+tr)*effectiveRate;
              await txn.insert('car_acquisitions',{
                'carId':d['carId'],'dealId':d['id'],'amount':a+co+re+tr,
                'currency':currency,'rate':effectiveRate,'amountAFN':totalPurchaseCostAFN,
                'date':dealDate.text.trim(),'source':'خرید ثبت‌شده در معاملات',
                'notes':'بهای خرید همراه کمیشن، ترمیم و انتقال؛ معامله #${d['id']}'
              });
              await txn.update('cars',{
                'buy':a+co+re+tr,'buyRate':effectiveRate,'buyCurrency':currency,
                'buyDate':dealDate.text.trim()
              },where:'id=?',whereArgs:[d['carId']]);
            }
            if(type=='مالچه/تبدیلی' && settlementStatus=='نقدی'){
              final difference=(a*effectiveRate)-(ia*effectiveIncomingRate);
              if(difference.abs()>0.009){
                await txn.insert('barter_settlements',{
                  'dealId':d['id'],'amountAFN':difference.abs(),
                  'direction':difference>0?'دریافت':'پرداخت',
                  'date':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
                  'method':'نقدی','notes':'تصفیه نقدی هنگام اصلاح مالچه'
                });
              }
            }
          });
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره اصلاحات'))
      ])));
  }
  Future<void> addCar() async {
    final name=TextEditingController(),plate=TextEditingController(),buy=TextEditingController(),rate=TextEditingController(text:'1'),notes=TextEditingController();
    final buyDate=TextEditingController(text:intl.DateFormat('yyyy-MM-dd').format(DateTime.now()));
    String? photo; String buyCurrency='AFN'; final picker=ImagePicker();
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:const Text('ثبت موتر'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      field(name,'نام/مدل موتر'),field(plate,'نمبر پلیت'),field(buy,'قیمت خرید'),
      DropdownButtonFormField<String>(value:buyCurrency,decoration:const InputDecoration(labelText:'واحد پول خرید'),items:const ['AFN','USD','PKR'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>set(()=>buyCurrency=v??'AFN')),
      field(rate,'نرخ تبدیل به افغانی'),field(buyDate,'تاریخ خرید (YYYY-MM-DD)'),field(notes,'یادداشت'),
      OutlinedButton.icon(onPressed:()async{final x=await picker.pickImage(source:ImageSource.camera);if(x!=null)set(()=>photo=x.path);},icon:const Icon(Icons.camera_alt),label:const Text('عکس با دوربین')),
      OutlinedButton.icon(onPressed:()async{final x=await picker.pickImage(source:ImageSource.gallery);if(x!=null)set(()=>photo=x.path);},icon:const Icon(Icons.photo),label:const Text('انتخاب از گالری'))
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()async{
      final price=double.tryParse(buy.text),exchange=double.tryParse(rate.text);
       if(name.text.trim().isEmpty||price==null||price<0||
           (buyCurrency!='AFN'&&(exchange==null||!exchange.isFinite||exchange<=0))||
           DateTime.tryParse(buyDate.text.trim())==null){
         ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام موتر و قیمت معتبر را وارد کنید؛ برای افغانی نرخ لازم نیست')));return;
       }
       final effectiveRate=buyCurrency=='AFN'?1.0:exchange!;
       final carDate=buyDate.text.trim(),amountAFN=price*effectiveRate;
      final savedPhoto=photo==null?null:await Store.persistImagePath(photo!,'car_photos');
       await Store.db.transaction((txn)async{
         final carId=await txn.insert('cars',{'name':name.text.trim(),'plate':plate.text.trim(),'buy':price,'buyDate':carDate,'buyRate':effectiveRate,'buyCurrency':buyCurrency,'photo':savedPhoto,'notes':notes.text});
         await txn.insert('car_acquisitions',{'carId':carId,'dealId':null,'amount':price,'currency':buyCurrency,'rate':effectiveRate,'amountAFN':amountAFN,'date':carDate,'source':'خرید ابتدایی','notes':'ثبت اولیه موتر'});
      });
      if(ctx.mounted)Navigator.pop(ctx);await refresh();
    },child:const Text('ذخیره'))])));
  }
  Future<void> addDeal() async {
    final unavailableCarIds=deals.where((d)=>d['type']=='فروش'||d['type']=='مالچه/تبدیلی').map((d)=>d['carId']).whereType<int>().toSet();
    final availableCars=cars.where((c)=>!unavailableCarIds.contains(c['id'])).toList();
    final newCarName=TextEditingController(),newCarPlate=TextEditingController();
    final amount=TextEditingController(),rate=TextEditingController(text:'1'),person=TextEditingController(),
      commission=TextEditingController(text:'0'),repair=TextEditingController(text:'0'),
      transport=TextEditingController(text:'0'),transportFrom=TextEditingController(),
      transportTo=TextEditingController(),transportProvider=TextEditingController(),
      incomingAmount=TextEditingController(text:'0'),incomingRate=TextEditingController(text:'1'),
      barterCounterparty=TextEditingController(),barterDueDate=TextEditingController(),notes=TextEditingController();
     final dealDate=TextEditingController(text:intl.DateFormat('yyyy-MM-dd').format(DateTime.now()));
    String type='خرید',currency='AFN',incomingCurrency='AFN',settlementStatus='نقدی';
    String? saleDocumentSourcePath, purchaseDocumentSourcePath, purchasePhotoSourcePath;
    int? carId=availableCars.isEmpty?null:availableCars.first['id'] as int;
    int? incomingCarId=availableCars.length>1?availableCars[1]['id'] as int:null;
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(
      title:const Text('ثبت معامله'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع معامله'),items:['خرید','فروش','مالچه/تبدیلی'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>type=v!)),
        if(type=='خرید') ...[
          const Align(alignment:Alignment.centerRight,child:Text('مشخصات موتر خریداری‌شده',style:TextStyle(fontWeight:FontWeight.bold))),
          field(newCarName,'نام/مدل موتر جدید'),field(newCarPlate,'نمبر پلیت موتر جدید'),
          OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.camera,imageQuality:85);if(x!=null)set(()=>purchasePhotoSourcePath=x.path);},icon:const Icon(Icons.camera_alt),label:const Text('عکس موتر با دوربین')),
          OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);if(x!=null)set(()=>purchasePhotoSourcePath=x.path);},icon:const Icon(Icons.photo_library),label:const Text('عکس موتر از گالری')),
          if(purchasePhotoSourcePath!=null) const Text('عکس موتر انتخاب شده است',style:TextStyle(color:Colors.green)),
          OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.camera,imageQuality:85);if(x!=null)set(()=>purchaseDocumentSourcePath=x.path);},icon:const Icon(Icons.camera_alt),label:const Text('عکس سند خرید با دوربین')),
          OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);if(x!=null)set(()=>purchaseDocumentSourcePath=x.path);},icon:const Icon(Icons.photo_library),label:const Text('سند خرید از گالری')),
          if(purchaseDocumentSourcePath!=null) const Text('سند خرید انتخاب شده است',style:TextStyle(color:Colors.green)),
        ] else DropdownButtonFormField<int>(menuMaxHeight:520,value:carId,decoration:const InputDecoration(labelText:'موتر مورد معامله'),items:availableCars.map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text('${c['name']} | ${c['plate'] ?? '-'}'))).toList(),onChanged:(v)=>set((){carId=v;if(incomingCarId==carId){final alternatives=availableCars.where((c)=>c['id']!=carId).toList();incomingCarId=alternatives.isEmpty?null:alternatives.first['id'] as int;}})),
        field(amount,'ارزش موتر واگذار‌شده'),
        DropdownButtonFormField<String>(value:currency,decoration:const InputDecoration(labelText:'واحد پول موتر واگذار‌شده'),items:['AFN','USD','PKR'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>currency=v!)),
        field(rate,'نرخ ارز موتر واگذار‌شده'),
        if(type=='مالچه/تبدیلی') ...[
          DropdownButtonFormField<int>(menuMaxHeight:520,value:incomingCarId,decoration:const InputDecoration(labelText:'موتر دریافتی (باید متفاوت باشد)'),items:availableCars.where((c)=>c['id']!=carId).map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text('${c['name']} | ${c['plate'] ?? '-'}'))).toList(),onChanged:(v)=>set(()=>incomingCarId=v)),
          field(incomingAmount,'ارزش موتر دریافتی'),
          DropdownButtonFormField<String>(value:incomingCurrency,decoration:const InputDecoration(labelText:'واحد پول موتر دریافتی'),items:['AFN','USD','PKR'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>incomingCurrency=v!)),
          field(incomingRate,'نرخ ارز موتر دریافتی'),
          DropdownButtonFormField<String>(value:settlementStatus,decoration:const InputDecoration(labelText:'وضعیت تفاوت مالچه'),items:['نقدی','باقی‌مانده'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>settlementStatus=v!)),
          field(barterCounterparty,'طرف حساب تفاوت مالچه'),
          field(barterDueDate,'تاریخ وعده پرداخت (اختیاری)')
        ],
        field(dealDate,'تاریخ معامله (YYYY-MM-DD)'),field(person,'طرف معامله'),field(commission,'کمیشن'),field(repair,'مصارف ترمیم'),
        field(transport,'مصارف انتقال از ولایت دیگر'),field(transportFrom,'مبدأ انتقال (ولایت/شهر)'),
        field(transportTo,'مقصد انتقال'),field(transportProvider,'راننده/شرکت انتقال'),field(notes,'یادداشت'),
        if(type=='فروش') ...[
          const Align(alignment:Alignment.centerRight,child:Text('سند فروش موتر',style:TextStyle(fontWeight:FontWeight.bold))),
          OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.camera,imageQuality:85);if(x!=null)set(()=>saleDocumentSourcePath=x.path);},icon:const Icon(Icons.camera_alt),label:const Text('عکس سند فروش با دوربین')),
          OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);if(x!=null)set(()=>saleDocumentSourcePath=x.path);},icon:const Icon(Icons.photo_library),label:const Text('انتخاب سند فروش از گالری')),
          if(saleDocumentSourcePath!=null) const Text('سند فروش انتخاب شده است',style:TextStyle(color:Colors.green)),
        ]
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final a=double.tryParse(amount.text),r=double.tryParse(rate.text);
          final ia=double.tryParse(incomingAmount.text),ir=double.tryParse(incomingRate.text);
          final tr=double.tryParse(transport.text),co=double.tryParse(commission.text),re=double.tryParse(repair.text);
          if(a==null||a<=0||(currency!='AFN'&&(r==null||!r.isFinite||r<=0))||ia==null||ia<0||(incomingCurrency!='AFN'&&(ir==null||!ir.isFinite||ir<=0))||tr==null||tr<0||co==null||co<0||re==null||re<0||DateTime.tryParse(dealDate.text.trim())==null){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ، نرخ یا مصارف معتبر نیست')));return;
          }
          if(type=='خرید' && newCarName.text.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام/مدل موتر خریداری‌شده را وارد کنید')));return;}
          if(type!='خرید' && carId==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای این معامله یک موتر موجود انتخاب کنید')));return;}
          if(type=='مالچه/تبدیلی' && (incomingCarId==null || incomingCarId==carId)){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای مالچه دو موتر ثبت‌شده و متفاوت را انتخاب کنید')));return;
          }
          if(type=='مالچه/تبدیلی' && ia<=0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('ارزش موتر دریافتی را وارد کنید')));return;}
          if(type=='مالچه/تبدیلی' && settlementStatus=='باقی‌مانده' && barterCounterparty.text.trim().isEmpty){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('برای تفاوت باقی‌مانده، طرف حساب را مشخص کنید')));return;
          }
          final savedSaleDocumentPath=type=='فروش' && saleDocumentSourcePath!=null
              ? await Store.persistImagePath(saleDocumentSourcePath!,'car_documents')
              : null;
          final effectiveRate=currency=='AFN'?1.0:r!;
          final effectiveIncomingRate=incomingCurrency=='AFN'?1.0:ir!;
          final savedPurchasePhoto=type=='خرید' && purchasePhotoSourcePath!=null?await Store.persistImagePath(purchasePhotoSourcePath!,'car_photos'):null;
          final savedPurchaseDocument=type=='خرید' && purchaseDocumentSourcePath!=null?await Store.persistImagePath(purchaseDocumentSourcePath!,'car_documents'):null;
          await Store.db.transaction<int>((txn)async{
            if(type=='خرید'){
              final plate=newCarPlate.text.trim();
              if(plate.isNotEmpty){
                final duplicate=await txn.query('cars',where:'LOWER(TRIM(COALESCE(plate,\'\')))=LOWER(?)',whereArgs:[plate],limit:1);
                if(duplicate.isNotEmpty)throw StateError('این نمبر پلیت قبلاً ثبت شده است');
              }
              carId=await txn.insert('cars',{'name':newCarName.text.trim(),'plate':plate,'buy':a+co+re+tr,'buyDate':dealDate.text.trim(),'buyRate':effectiveRate,'buyCurrency':currency,'photo':savedPurchasePhoto,'notes':'ایجاد خودکار از معامله خرید'});
            }
            if(carId==null)throw StateError('موتر انتخاب نشده است');
            if(type!='خرید'){
              final priorSales=await txn.query('deals',where:'carId=? AND (type=? OR type=?)',whereArgs:[carId,'فروش','مالچه/تبدیلی'],limit:1);
              if(priorSales.isNotEmpty)throw StateError('این موتر قبلاً فروخته یا در مالچه واگذار شده است');
            }
            final id=await txn.insert('deals',{
              'carId':carId,'type':type,'amount':a,'currency':currency,
              'date':dealDate.text.trim(),'rate':effectiveRate,
              'person':person.text,'commission':co,'repair':re,'transport':tr,
              'transportFrom':transportFrom.text,'transportTo':transportTo.text,
              'transportProvider':transportProvider.text,
              'incomingCarId':type=='مالچه/تبدیلی'?incomingCarId:null,
              'barterIncomingAmount':type=='مالچه/تبدیلی'?ia:0,
              'barterIncomingCurrency':incomingCurrency,'barterIncomingRate':effectiveIncomingRate,
              'barterSettlementStatus':type=='مالچه/تبدیلی'?settlementStatus:'نقدی',
              'barterCounterparty':type=='مالچه/تبدیلی'?barterCounterparty.text.trim():'',
              'barterDueDate':type=='مالچه/تبدیلی'?barterDueDate.text.trim():'',
              'notes':notes.text
            });
            if(type=='خرید' && savedPurchaseDocument!=null){await txn.insert('documents',{'carId':carId,'dealId':id,'kind':'سند خرید','path':savedPurchaseDocument,'createdAt':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),'notes':''});}
            // Post real cash movements atomically with the deal.
            if(type=='خرید'){
              await txn.insert('cash_ledger',{'direction':'خرج','amount':a+co+re+tr,'currency':currency,'date':dealDate.text.trim(),'category':'پرداخت خرید موتر و مصارف','sourceType':'deal','sourceId':id,'notes':'خرید موتر #$carId'});
            } else if(type=='فروش'){
              await txn.insert('cash_ledger',{'direction':'دخل','amount':a,'currency':currency,'date':dealDate.text.trim(),'category':'دریافت فروش موتر','sourceType':'deal','sourceId':id,'notes':'فروش موتر #$carId'});
              if(co>0) await txn.insert('cash_ledger',{'direction':'خرج','amount':co,'currency':currency,'date':dealDate.text.trim(),'category':'کمیشن فروش','sourceType':'deal','sourceId':id});
              if(re>0) await txn.insert('cash_ledger',{'direction':'خرج','amount':re,'currency':currency,'date':dealDate.text.trim(),'category':'ترمیم موتر','sourceType':'deal','sourceId':id});
              if(tr>0) await txn.insert('cash_ledger',{'direction':'خرج','amount':tr,'currency':currency,'date':dealDate.text.trim(),'category':'انتقال موتر','sourceType':'deal','sourceId':id});
            } else if(type=='مالچه/تبدیلی' && settlementStatus=='نقدی'){
              final difference=(a*effectiveRate)-(ia*effectiveIncomingRate);
              if(difference.abs()>0.009) await txn.insert('cash_ledger',{'direction':difference>0?'دخل':'خرج','amount':difference.abs()/effectiveRate,'currency':currency,'date':dealDate.text.trim(),'category':'تصفیه نقدی تفاوت مالچه','sourceType':'deal','sourceId':id,'notes':'تفاوت محاسبه‌شده به AFN؛ معادل واحد پول معامله واگذار‌شده'});
            }
            if(type=='خرید'){
              final totalPurchase=a+co+re+tr;
              await txn.insert('car_acquisitions',{
                'carId':carId,'dealId':id,'amount':totalPurchase,
                'currency':currency,'rate':effectiveRate,'amountAFN':totalPurchase*effectiveRate,
                'date':dealDate.text.trim(),'source':'خرید ثبت‌شده در معاملات',
                'notes':'بهای خرید همراه کمیشن، ترمیم و انتقال؛ معامله #$id'
              });
              await txn.update('cars',{
                'buy':totalPurchase,'buyRate':effectiveRate,'buyCurrency':currency,
                'buyDate':dealDate.text.trim()
              },where:'id=?',whereArgs:[carId]);
            }
            if(type=='فروش' && savedSaleDocumentPath!=null){
              await txn.insert('documents',{
                'carId':carId,'dealId':id,'kind':'سند فروش','path':savedSaleDocumentPath,
                'createdAt':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
                'notes':'سند متصل به معامله فروش #$id'
              });
            }
            if(type=='مالچه/تبدیلی' && incomingCarId!=null){
              await txn.insert('car_acquisitions',{'carId':incomingCarId,'dealId':id,'amount':ia,'currency':incomingCurrency,'rate':effectiveIncomingRate,'amountAFN':ia*effectiveIncomingRate,'date':dealDate.text.trim(),'source':'مالچه/تبدیلی','notes':'ارزش موتر دریافتی در معامله #$id'});
              final latestIncoming=await txn.query('car_acquisitions',where:'carId=?',whereArgs:[incomingCarId],orderBy:'date DESC,id DESC',limit:1);
              if(latestIncoming.isNotEmpty){
                final latest=latestIncoming.first;
                await txn.update('cars',{'buy':latest['amount'],'buyRate':latest['rate'],'buyCurrency':latest['currency'],'buyDate':latest['date']},where:'id=?',whereArgs:[incomingCarId]);
              }
            }
            if(type=='مالچه/تبدیلی' && settlementStatus=='نقدی'){
              final difference=(a*effectiveRate)-(ia*effectiveIncomingRate);
              if(difference.abs()>0.009){
                await txn.insert('barter_settlements',{
                  'dealId':id,'amountAFN':difference.abs(),
                  'direction':difference>0?'دریافت':'پرداخت',
                  'date':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
                  'method':'نقدی','notes':'تصفیه نقدی هنگام ثبت مالچه'
                });
              }
            }
            return id;
          });
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره معامله'))
      ])));
  }
  Future<void> addPartner() async {
    final name=TextEditingController(),capital=TextEditingController(),
      withdraw=TextEditingController(),profit=TextEditingController();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('ثبت شریک'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        field(name,'نام شریک'),field(capital,'سرمایه ابتدایی'),
        field(withdraw,'برداشت ابتدایی (اختیاری)'),field(profit,'مفاد ابتدایی (اختیاری)')
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final cap=double.tryParse(capital.text.trim());
          final wd=withdraw.text.trim().isEmpty?0.0:double.tryParse(withdraw.text.trim());
          final pf=profit.text.trim().isEmpty?0.0:double.tryParse(profit.text.trim());
          if(name.text.trim().isEmpty||cap==null||!cap.isFinite||cap<0||
              wd==null||!wd.isFinite||wd<0||pf==null||!pf.isFinite){
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content:Text('نام و سرمایه معتبر وارد کنید؛ برداشت و مفاد می‌تواند خالی باشد'))
            );return;
          }
          final now=intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
          await Store.db.transaction((txn)async{
            final partnerId=await txn.insert('partners',{
              'name':name.text.trim(),'capital':cap,'withdrawn':wd,'profit':pf
            });
            if(cap>0)await txn.insert('partner_ledger',{
              'partnerId':partnerId,'kind':'سرمایه','amount':cap,
              'date':now,'notes':'سرمایه ابتدایی'
            });
            if(wd>0)await txn.insert('partner_ledger',{
              'partnerId':partnerId,'kind':'برداشت','amount':wd,
              'date':now,'notes':'برداشت ابتدایی'
            });
            if(pf!=0)await txn.insert('partner_ledger',{
              'partnerId':partnerId,'kind':'تعدیل مفاد','amount':pf,
              'date':now,'notes':'مفاد ابتدایی دستی؛ نه محاسبه خودکار'
            });
          });
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره'))
      ]
    ));
  }
  Future<void> showPartnerLedger(Map<String,dynamic> partner) async {
    final entries=await Store.db.query('partner_ledger',where:'partnerId=?',whereArgs:[partner['id']],orderBy:'date DESC,id DESC');
    if(!mounted)return;
    final summary=calculatePartnerAccountSummary(
      ledgerEntries:entries,
      profitAdjustment:double.tryParse('${partner['profit']}')??0,
    );
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:Text('گردش حساب ${partner['name']}'),
      content:SizedBox(width:420,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('مجموع سرمایه ثبت‌شده: ${summary.capital.toStringAsFixed(2)} افغانی'),
        Text('مجموع برداشت ثبت‌شده: ${summary.withdrawals.toStringAsFixed(2)} افغانی'),
        Text('مفاد/تعدیلات دستی فعلی: ${summary.profit.toStringAsFixed(2)} افغانی'),
        Text(summary.amountOwed>0?'بدهکاری شریک به حساب: ${summary.amountOwed.toStringAsFixed(2)} افغانی':'مانده حساب شریک: ${summary.amountAvailable.toStringAsFixed(2)} افغانی'),
        const Divider(),
        if(entries.isEmpty) const Text('هنوز گردش حساب ثبت نشده است.'),
        ...entries.map((e)=>ListTile(dense:true,title:Text('${e['kind']} | ${e['amount']} افغانی'),subtitle:Text('${e['date']}\n${e['notes']}'))),
      ]))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن')),
        OutlinedButton.icon(
          onPressed:(){Navigator.pop(ctx);addPartnerEntry(partner);},
          icon:const Icon(Icons.add_card),
          label:const Text('ثبت گردش جدید'),
        ),
        FilledButton.icon(
          onPressed:(){Navigator.pop(ctx);editPartner(partner);},
          icon:const Icon(Icons.edit),
          label:const Text('اصلاح حساب شریک'),
        ),
      ],
    ));
  }
  Future<void> addPartnerEntry(Map<String,dynamic> partner) async {
    String kind='سرمایه';
    final amount=TextEditingController();
    final date=TextEditingController(text:intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()));
    final notes=TextEditingController();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:Text('ثبت گردش حساب ${partner['name']}'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:kind,decoration:const InputDecoration(labelText:'نوع گردش'),items:const ['سرمایه','برداشت','برگشت برداشت','تعدیل مفاد'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v){if(v!=null)kind=v;}),
        field(amount,'مبلغ افغانی'),field(date,'تاریخ و ساعت (YYYY-MM-DD HH:mm)'),field(notes,'یادداشت'),
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final value=double.tryParse(amount.text.trim());
          if(value==null||!value.isFinite||value<=0||DateTime.tryParse(date.text.trim())==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ مثبت و تاریخ معتبر وارد کنید')));return;}
          final partnerId=partner['id'] as int;
          final currentWithdrawn=double.tryParse('${partner['withdrawn']}')??0;
          if(kind=='برگشت برداشت'&&value>currentWithdrawn+0.009){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ برگشت از مجموع برداشت بیشتر است')));
            return;
          }
          await Store.db.transaction((txn)async{
            final rows=await txn.query('partners',where:'id=?',whereArgs:[partnerId],limit:1);
            if(rows.isEmpty)throw StateError('شریک پیدا نشد');
            final current=rows.first;
            final cap=double.tryParse('${current['capital']}')??0;
            final wd=double.tryParse('${current['withdrawn']}')??0;
            final pf=double.tryParse('${current['profit']}')??0;
            if(kind=='برگشت برداشت'&&value>wd+0.009){
              throw StateError('مبلغ برگشت از مجموع برداشت بیشتر است');
            }
            await txn.insert('partner_ledger',{'partnerId':partnerId,'kind':kind,'amount':value,'date':date.text.trim(),'notes':notes.text.trim()});
            await txn.update('partners',{'capital':kind=='سرمایه'?cap+value:cap,'withdrawn':kind=='برداشت'?wd+value:kind=='برگشت برداشت'?wd-value:wd,'profit':kind=='تعدیل مفاد'?pf+value:pf},where:'id=?',whereArgs:[partnerId]);
          });
          if(ctx.mounted)Navigator.pop(ctx);await refresh();
          final updated=partners.firstWhere((x)=>x['id']==partnerId);await showPartnerLedger(updated);
        },child:const Text('ثبت گردش')),
      ],
    ));
  }
  Future<void> editPartner(Map<String,dynamic> partner) async {
    final name=TextEditingController(text:'${partner['name'] ?? ''}');
    final capital=TextEditingController(text:'${partner['capital'] ?? 0}');
    final withdrawn=TextEditingController(text:'${partner['withdrawn'] ?? 0}');
    final profit=TextEditingController(text:'${partner['profit'] ?? 0}');
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('اصلاح حساب شریک'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        field(name,'نام شریک'),field(capital,'مجموع سرمایه'),field(withdrawn,'مجموع برداشت'),field(profit,'مفاد شریک')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final cap=double.tryParse(capital.text),wd=double.tryParse(withdrawn.text),pf=double.tryParse(profit.text);
          if(name.text.trim().isEmpty||cap==null||cap<0||wd==null||wd<0||pf==null){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نام و ارقام معتبر را وارد کنید')));return;
          }
          final oldCap=double.tryParse('${partner['capital']}')??0,oldWd=double.tryParse('${partner['withdrawn']}')??0,oldPf=double.tryParse('${partner['profit']}')??0;
          final now=intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
          await Store.db.transaction((txn)async{
            await txn.update('partners',{'name':name.text.trim(),'capital':cap,'withdrawn':wd,'profit':pf},where:'id=?',whereArgs:[partner['id']]);
            final capDelta=cap-oldCap,wdDelta=wd-oldWd,pfDelta=pf-oldPf;
            if(capDelta.abs()>0.009)await txn.insert('partner_ledger',{'partnerId':partner['id'],'kind':capDelta>0?'افزایش سرمایه':'کاهش سرمایه','amount':capDelta.abs(),'date':now,'notes':'اصلاح مجموع قبلی'});
            if(wdDelta.abs()>0.009)await txn.insert('partner_ledger',{'partnerId':partner['id'],'kind':wdDelta>0?'برداشت':'برگشت برداشت','amount':wdDelta.abs(),'date':now,'notes':'اصلاح مجموع قبلی'});
            if(pfDelta.abs()>0.009)await txn.insert('partner_ledger',{'partnerId':partner['id'],'kind':'تعدیل مفاد','amount':pfDelta,'date':now,'notes':'تعدیل دستی؛ نیازمند تطبیق با سود واقعی'});
          });
          if(ctx.mounted)Navigator.pop(ctx);await refresh();
        },child:const Text('ذخیره اصلاحات'))
      ]
    ));
  }
  Widget cashboxPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('موجودی نقدی صندوق',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    ...cashCurrencies.map((currency){
      final balance=cashBalance(cashEntries.cast<Map<String,Object?>>(),currency);
      return Card(child:ListTile(leading:const Icon(Icons.account_balance_wallet),title:Text(currency),trailing:Text(balance.toStringAsFixed(2),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18))));
    }),
    const SizedBox(height:12),
    const Text('تاریخچه دخل و خرج',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    ...cashEntries.map((entry)=>Card(child:ListTile(
      leading:Icon(entry['direction']=='دخل'?Icons.south_west:Icons.north_east,color:entry['direction']=='دخل'?Colors.green:Colors.red),
      title:Text('${entry['category']} | ${entry['amount']} ${entry['currency']}'),
      subtitle:Text('${entry['date']} | ${entry['notes'] ?? ''}'),
      trailing:Text(entry['direction'] ?? ''),
    )))
  ]));
  Future<void> addCashEntry() async {
    final amount=TextEditingController(), date=TextEditingController(text:intl.DateFormat('yyyy-MM-dd').format(DateTime.now())), category=TextEditingController(), notes=TextEditingController();
    String direction='دخل', currency='AFN';
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(
      title:const Text('ثبت دخل و خرج صندوق'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:direction,decoration:const InputDecoration(labelText:'نوع ثبت'),items:const [DropdownMenuItem(value:'دخل',child:Text('دخل')),DropdownMenuItem(value:'خرج',child:Text('خرج'))],onChanged:(v)=>set(()=>direction=v!)),
        field(amount,'مبلغ'),DropdownButtonFormField<String>(value:currency,decoration:const InputDecoration(labelText:'واحد پول'),items:cashCurrencies.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>set(()=>currency=v!)),
        field(date,'تاریخ (YYYY-MM-DD)'),field(category,'عنوان/دلیل'),field(notes,'یادداشت')
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:()async{
          final value=double.tryParse(amount.text.trim());
          if(value==null||!value.isFinite||value<=0||category.text.trim().isEmpty||DateTime.tryParse(date.text.trim())==null){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مبلغ، تاریخ و عنوان معتبر وارد کنید')));return;
          }
          await Store.db.insert('cash_ledger',{'direction':direction,'amount':value,'currency':currency,'date':date.text.trim(),'category':category.text.trim(),'sourceType':'manual','notes':notes.text.trim()});
          if(ctx.mounted)Navigator.pop(ctx);
          await refresh();
        },child:const Text('ذخیره'))
      ]
    )));
  }

  Future<void> exportBackup() async {
    try {
      final file=await OfflineBackupService.create(Store.db);
      await SharePlus.instance.share(ShareParams(
        title:'پشتیبان حسابداری موترفروشی',
        text:'فایل پشتیبان اطلاعات و اسناد موتر',
        files:[XFile(file.path)],
      ));
    } catch(e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تهیه پشتیبان ناموفق بود: $e')));
    }
  }

  Future<void> importBackup() async {
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('تأیید بازیابی'),
      content:const Text('بازیابی، اطلاعات فعلی را با فایل پشتیبان جایگزین می‌کند. پیش از ادامه، از اطلاعات فعلی پشتیبان بگیرید.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ادامه')),
      ],
    ));
    if(confirmed!=true)return;
    try {
      final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:true);
      if(picked==null||picked.files.isEmpty)return;
      final selected=picked.files.single;
      final raw=selected.bytes!=null
          ?utf8.decode(selected.bytes!)
          :selected.path!=null?await File(selected.path!).readAsString():null;
      if(raw==null)throw const FormatException('فایل قابل خواندن نیست');
      await OfflineBackupService.restore(Store.db,raw);
      await refresh();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('بازیابی اطلاعات موفق بود.')));
    } catch(e) {
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('بازیابی انجام نشد: $e')));
    }
  }

  Widget field(TextEditingController c,String label)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),child:TextField(controller:c,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),keyboardType:label.contains('نام')||label.contains('یادداشت')||label.contains('طرف')||label.contains('پلیت')||label.contains('مبدأ')||label.contains('مقصد')||label.contains('راننده')||label.contains('شرکت')||label.contains('تاریخ')?TextInputType.text:const TextInputType.numberWithOptions(decimal:true)));
}