import 'package:flutter/material.dart';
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
    db = await openDatabase(p.join(dir, 'car_accounting_dari.db'), version: 2,
      onCreate: (d, v) async {
        await d.execute('CREATE TABLE cars(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, plate TEXT, buy REAL, buyDate TEXT, buyRate REAL, photo TEXT, notes TEXT)');
        await d.execute('CREATE TABLE deals(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER, type TEXT, amount REAL, currency TEXT, date TEXT, rate REAL, person TEXT, commission REAL, repair REAL, notes TEXT)');
        await d.execute('CREATE TABLE partners(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, capital REAL, withdrawn REAL, profit REAL)');
        await d.execute('CREATE TABLE documents(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, kind TEXT NOT NULL, path TEXT NOT NULL, createdAt TEXT NOT NULL, notes TEXT)');
      },
      onUpgrade: (d, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await d.execute('CREATE TABLE documents(id INTEGER PRIMARY KEY AUTOINCREMENT, carId INTEGER NOT NULL, kind TEXT NOT NULL, path TEXT NOT NULL, createdAt TEXT NOT NULL, notes TEXT)');
        }
      });
  }
  static Future<List<Map<String,dynamic>>> rows(String table) => db.query(table, orderBy:'id DESC');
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
  Widget carPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:cars.map((c)=>Card(child:ListTile(leading:const Icon(Icons.directions_car),title:Text(c['name']??''),subtitle:Text('پلیت: ${c['plate']??'-'} | خرید: ${c['buy']??0}'),onTap:()=>showCar(c),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('cars',c['id']))))).toList()));
  Widget dealPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:deals.map((d)=>Card(child:ListTile(leading:const Icon(Icons.receipt_long),title:Text('${d['type']} - ${d['amount']} ${d['currency']}'),subtitle:Text('${d['date']} | نرخ ${d['rate']} | کمیشن ${d['commission']}'),onTap:()=>showDeal(d),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('deals',d['id']))))).toList()));
  Widget partnerPage()=>RefreshIndicator(onRefresh:refresh,child:ListView(children:partners.map((x)=>Card(child:ListTile(leading:const Icon(Icons.person),title:Text(x['name']),subtitle:Text('سرمایه: ${x['capital']} | برداشت: ${x['withdrawn']} | مفاد: ${x['profit']}'),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>delete('partners',x['id']))))).toList()));
  Future<void> delete(String table,int id) async { await Store.db.delete(table,where:'id=?',whereArgs:[id]); await refresh(); }
  Future<void> showCar(Map<String,dynamic> c) async { await showDialog(context:context,builder:(_)=>AlertDialog(title:Text(c['name']),content:Text('پلیت: ${c['plate']}\nقیمت خرید: ${c['buy']}\nتاریخ خرید: ${c['buyDate']}\nنرخ ارز: ${c['buyRate']}\nیادداشت: ${c['notes']}'),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('بستن'))])); }
  Future<void> showDeal(Map<String,dynamic> d) async { await showDialog(context:context,builder:(_)=>AlertDialog(title:Text(d['type']),content:Text('مبلغ: ${d['amount']} ${d['currency']}\nتاریخ: ${d['date']}\nنرخ: ${d['rate']}\nطرف معامله: ${d['person']}\nکمیشن: ${d['commission']}\nترمیم: ${d['repair']}\nیادداشت: ${d['notes']}'),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('بستن'))])); }
  Future<void> addCar() async {
    final name=TextEditingController(),plate=TextEditingController(),buy=TextEditingController(),rate=TextEditingController(),notes=TextEditingController();
    String? photo; final picker=ImagePicker();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(title:const Text('ثبت موتر'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      field(name,'نام/مدل موتر'),field(plate,'نمبر پلیت'),field(buy,'قیمت خرید'),field(rate,'نرخ ارز خرید'),field(notes,'یادداشت'),
      OutlinedButton.icon(onPressed:()async{final x=await picker.pickImage(source:ImageSource.camera);if(x!=null)photo=x.path;},icon:const Icon(Icons.camera_alt),label:const Text('عکس با دوربین')),
      OutlinedButton.icon(onPressed:()async{final x=await picker.pickImage(source:ImageSource.gallery);if(x!=null)photo=x.path;},icon:const Icon(Icons.photo),label:const Text('انتخاب از گالری'))
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()async{await Store.db.insert('cars',{'name':name.text,'plate':plate.text,'buy':double.tryParse(buy.text)??0,'buyDate':intl.DateFormat('yyyy-MM-dd').format(DateTime.now()),'buyRate':double.tryParse(rate.text)??1,'photo':photo,'notes':notes.text});if(ctx.mounted)Navigator.pop(ctx);await refresh();},child:const Text('ذخیره'))]));
  }
  Future<void> addDeal() async {
    final amount=TextEditingController(),rate=TextEditingController(text:'1'),person=TextEditingController(),commission=TextEditingController(text:'0'),repair=TextEditingController(text:'0'),notes=TextEditingController();
    String type='خرید',currency='AFN'; int? carId=cars.isEmpty?null:cars.first['id'];
    await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:const Text('ثبت معامله'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع معامله'),items:['خرید','فروش','مالچه/تبدیلی'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>type=v!)),
      if(cars.isNotEmpty) DropdownButtonFormField<int>(value:carId,decoration:const InputDecoration(labelText:'موتر'),items:cars.map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text(c['name']))).toList(),onChanged:(v)=>set(()=>carId=v)),
      field(amount,'مبلغ'),DropdownButtonFormField<String>(value:currency,decoration:const InputDecoration(labelText:'واحد پول'),items:['AFN','USD','PKR'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>set(()=>currency=v!)),
      field(rate,'نرخ ارز همین معامله'),field(person,'طرف معامله'),field(commission,'کمیشن'),field(repair,'مصارف ترمیم'),field(notes,'یادداشت')
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()async{await Store.db.insert('deals',{'carId':carId,'type':type,'amount':double.tryParse(amount.text)??0,'currency':currency,'date':intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),'rate':double.tryParse(rate.text)??1,'person':person.text,'commission':double.tryParse(commission.text)??0,'repair':double.tryParse(repair.text)??0,'notes':notes.text});if(ctx.mounted)Navigator.pop(ctx);await refresh();},child:const Text('ذخیره'))])));
  }
  Future<void> addPartner() async {
    final name=TextEditingController(),capital=TextEditingController(),withdraw=TextEditingController(),profit=TextEditingController();
    await showDialog(context:context,builder:(ctx)=>AlertDialog(title:const Text('ثبت شریک'),content:Column(mainAxisSize:MainAxisSize.min,children:[field(name,'نام شریک'),field(capital,'سرمایه'),field(withdraw,'برداشت'),field(profit,'مفاد')]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()async{await Store.db.insert('partners',{'name':name.text,'capital':double.tryParse(capital.text)??0,'withdrawn':double.tryParse(withdraw.text)??0,'profit':double.tryParse(profit.text)??0});if(ctx.mounted)Navigator.pop(ctx);await refresh();},child:const Text('ذخیره'))]));
  }
  Widget field(TextEditingController c,String label)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),child:TextField(controller:c,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),keyboardType:label.contains('نام')||label.contains('یادداشت')||label.contains('طرف')||label.contains('پلیت')?TextInputType.text:const TextInputType.numberWithOptions(decimal:true)));
}