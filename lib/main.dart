import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'biometric.dart';
import 'extras.dart';
import 'invoice_pdf.dart';
import 'ledger.dart';
import 'manage.dart';
import 'report_page.dart';
import 'ui.dart';
import 'util.dart';

late Ledger l;
late String dbPath;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  dbPath = '${(await getApplicationDocumentsDirectory()).path}/acc.db';
  l = Ledger(dbPath, '-')..initUsers();
  loadUnit();
  runApp(MaterialApp(
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const App(),
  ));
}

int unit = 1; // 1 rial, 10 toman
bool external = false; // share sheet or file picker is open
String get unitName => unit == 10 ? 'تومان' : 'ریال';
void loadUnit() => unit = l.db.select("SELECT 1 FROM setting WHERE key='unit' AND value='10'").isEmpty ? 1 : 10;
String edit(int v) => unit == 1 || v % 10 == 0 ? '${v ~/ unit}' : '${v / unit}';
String money(int v) => '${edit(v).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} $unitName';
int number(String s) => (num.parse(latin(s).replaceAll(',', '')) * unit).round();

/// Asks for all fields; none may be empty. Labels containing PIN are hidden.
Future<List<String>?> ask(BuildContext context, String title, Map<String, String> fields) {
  final c = [for (final v in fields.values) TextEditingController(text: v)];
  final key = GlobalKey<FormState>();
  return showDialog(context: context, builder: (x) => AlertDialog(
    title: Text(title),
    content: Form(key: key, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < c.length; i++)
        TextFormField(controller: c[i],
            obscureText: fields.keys.elementAt(i).contains('PIN'),
            decoration: InputDecoration(labelText: fields.keys.elementAt(i)),
            validator: (v) => v!.trim().isEmpty && !fields.keys.elementAt(i).contains('اختیاری') ? 'لازم است' : null),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(x), child: const Text('انصراف')),
      FilledButton(onPressed: () {
        if (key.currentState!.validate()) Navigator.pop(x, [for (final e in c) e.text.trim()]);
      }, child: const Text('تأیید')),
    ],
  ));
}

Future<T?> pick<T>(BuildContext context, String title, Map<T, String> options) =>
    showDialog<T>(context: context, builder: (x) => SimpleDialog(title: Text(title), children: [
      for (final o in options.entries)
        SimpleDialogOption(onPressed: () => Navigator.pop(x, o.key), child: Text(o.value)),
    ]));

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  String? role;
  int tab = 0;
  late final AppLifecycleListener life;
  @override
  void initState() {
    super.initState();
    life = AppLifecycleListener(onHide: () {
      if (external || role == null) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => role = null);
    });
  }
  @override
  void dispose() { life.dispose(); super.dispose(); }

  Future<void> run(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('انجام نشد: $e')));
    }
    if (mounted) setState(() {});
  }

  Widget button(String text, Future<void> Function() f) =>
      tile(text.length, iconFor(text), text, '', onTap: () => run(f));

  ImageProvider? photo(String kind, int id) {
    final b = l.image(kind, id);
    return b == null ? null : ResizeImage(MemoryImage(b), width: 150);
  }

  Future<void> signIn() async {
    final first = !l.hasUsers;
    final v = await ask(context, first ? 'ساخت مدیر' : 'ورود', {'نام کاربری': '', 'PIN (حداقل ۴ رقم)': ''});
    if (v == null) return;
    if (first) l.addUser(v[0], latin(v[1]), 'admin');
    role = l.login(v[0], latin(v[1]));
    tab = 0;
    if (role == null) throw StateError('نام یا PIN نادرست است');
  }

  int sum(String where, [List<Object?> a = const []]) => (l.db.select(
      'SELECT SUM(debit-credit) v FROM post p JOIN entry e ON e.id=p.entry_id WHERE $where', a)
      .first['v'] as int?) ?? 0;
  List<Map<String, dynamic>> rows(String q) => l.db.select(q);

  List<Widget> dashboard() {
    final now = DateTime.now(), j = jalali(now);
    final today = DateTime(now.year, now.month, now.day);
    final month = fromShamsi('${j.y}/${j.m}/1');
    String iso(DateTime t) => t.toUtc().toIso8601String();
    int sales(DateTime from, [DateTime? to]) => -sum('account=4000 AND e.at>=? AND e.at<?',
        [iso(from), iso(to ?? DateTime(2200))]);
    final p = l.profit(month, now);
    final cards = [
      ('فروش ماه', sales(month), Icons.calendar_month),
      if (role != 'seller') ...[
        ('سود ناخالص ماه', p.gross, Icons.trending_up),
        ('سود خالص ماه', p.net, Icons.savings),
        ('صندوق', sum('account=1000'), Icons.account_balance_wallet),
        ('بانک', sum('account=1010'), Icons.account_balance),
        ('مطالبات', sum('account=1100'), Icons.call_received),
        ('بدهی', -sum('account=2100'), Icons.call_made),
        ('چک دریافتی', sum('account=1300'), Icons.receipt_long),
        ('چک پرداختی', -sum('account=2300'), Icons.payments),
      ],
    ];
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final due = l.db.select("SELECT 1 FROM cheque WHERE status='pending' AND due<=?",
        [iso(today.add(const Duration(days: 7)))]).length;
    return [
      hero('فروش امروز', money(sales(today)), 'فروش این ماه: ${money(sales(month))}'),
      const SizedBox(height: 8),
      button('فاکتور جدید', newInvoice),
      if (role != 'seller') button('هشدارها و تحلیل‌های هوشمند', () => analysis(context)),
      if (role != 'seller' && due > 0)
        tile(6, Icons.notifications_active, '$due چک نزدیک سررسید', 'تا ۷ روز آینده یا گذشته', onTap: () => run(() => cheques(context))),
      GridView.count(
          shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 4 : 2,
          mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.12,
          children: [for (var i = 0; i < cards.length; i++)
            statCard(cards[i].$1, money(cards[i].$2), cards[i].$3, palette[i % palette.length])]),
      const SizedBox(height: 10),
      salesChart([for (final d in days)
        (label: '${jalali(d).d}', value: sales(d, DateTime(d.year, d.month, d.day + 1)))]),
    ];
  }

  String query = '';
  String norm(String s) => latin(s).replaceAll('ي', 'ی').replaceAll('ك', 'ک').toLowerCase();
  bool found(Iterable<Object?> values) => norm(values.join(' ')).contains(norm(query));
  Widget searchBox() => Padding(padding: const EdgeInsets.all(6), child: TextField(
      key: ValueKey(tab), onChanged: (v) => setState(() => query = v),
      decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'جست‌وجو', border: OutlineInputBorder())));

  Future<void> productMenu(int id) async {
    final a = await pick(context, 'محصول', {'edit': 'مشاهده و ویرایش', 'image': 'تغییر تصویر'});
    if (a == 'edit' && mounted) return editForm(context, 'product', id);
    if (a == 'image') {
      final bytes = await pickImage();
      if (bytes != null) l.setImage('product', id, bytes);
    }
  }

  Future<void> newInvoice() async {
    final sale = role == 'seller' ? true
        : await pick(context, 'نوع', {true: 'فروش', false: 'خرید'});
    if (sale == null || !mounted) return;
    final party = await pick(context, 'طرف حساب',
        {for (final r in rows('SELECT * FROM party')) r['id'] as int: r['name'] as String});
    if (party == null) return;
    final items = <Item>[];
    do {
      if (!mounted) return;
      final id = await pick(context, 'کالا',
          {for (final r in rows('SELECT * FROM product')) r['id'] as int: r['name'] as String});
      if (id == null || !mounted) break;
      final v = await ask(context, 'ردیف', {'تعداد': '1', 'قیمت واحد ($unitName)': '', 'تخفیف ردیف': '0'});
      if (v == null) break;
      items.add((product: id, qty: (double.parse(latin(v[0])) * 1000).round(),
          price: number(v[1]), discount: number(v[2])));
    } while (mounted && await pick(context, 'ردیف دیگر؟', {true: 'بله', false: 'خیر'}) == true);
    if (items.isEmpty || !mounted) return;
    final v = await ask(context, 'جمع فاکتور', {'تخفیف کلی': '0', 'هزینه حمل': '0', 'مالیات': '0'});
    if (v == null) return;
    l.invoice(sale: sale, party: party, items: items,
        discount: number(v[0]), freight: number(v[1]), tax: number(v[2]));
  }

  Future<void> invoiceMenu(int id) async {
    final d = l.db.select('SELECT * FROM doc WHERE id=?', [id]).first;
    final sale = d['sale'] == 1;
    final a = await pick(context, 'فاکتور $id', {
      if (sale) 'print': 'چاپ / ذخیره PDF',
      if (sale) 'share': 'ارسال PDF',
      if (role != 'seller') 'cheque': 'تسویه با چک',
      'pay': 'دریافت / پرداخت',
      'adv': 'تسویه از پیش‌دریافت',
      if (role == 'admin') 'void': 'ابطال',
    });
    if (a == 'void') l.voidDoc(id);
    if (!mounted || a == null || a == 'void') return;
    if (a == 'cheque') return chequeForm(context, incoming: sale, party: d['party_id'] as int, doc: id);
    if (a == 'print' || a == 'share') {
      final bytes = await invoicePdf(l, id, await rootBundle.load('assets/Vazirmatn-Regular.ttf'));
      external = true;
      try {
        if (a == 'print') {
          await Printing.layoutPdf(onLayout: (_) => bytes);
        } else {
          await Printing.sharePdf(bytes: bytes, filename: 'invoice-$id.pdf');
        }
      } finally { external = false; }
      return;
    }
    final v = await ask(context, 'مبلغ', a == 'adv'
        ? {'مبلغ': edit(l.remaining(id))}
        : {'نقدی': edit(l.remaining(id)), 'بانک / کارت‌خوان': '0'});
    if (v == null) return;
    if (a == 'adv') {
      l.applyAdvance(id, number(v[0]));
    } else {
      l.pay(id, [
        if (number(v[0]) != 0) (account: 1000, amount: number(v[0])),
        if (number(v[1]) != 0) (account: 1010, amount: number(v[1])),
      ]);
    }
  }

  Future<void> partyMenu(int id) async {
    final a = await pick(context, 'طرف حساب', {'st': 'دفتر حساب', 'adv': 'ثبت پیش‌دریافت', 'edit': 'مشاهده و ویرایش مشخصات', 'image': 'افزودن / تغییر عکس'});
    if (a == 'image') {
      final bytes = await pickImage();
      if (bytes != null) l.setImage('party', id, bytes);
      return;
    }
    if (a == 'edit' && mounted) return editForm(context, 'party', id);
    if (a == null || !mounted) return;
    if (a == 'adv') {
      final v = await ask(context, 'پیش‌دریافت', {'مبلغ': '', 'حساب (1000 صندوق، 1010 بانک)': '1000'});
      if (v != null) l.advance(id, (account: int.parse(latin(v[1])), amount: number(v[0])));
      return;
    }
    final now = DateTime.now();
    final v = await ask(context, 'بازه شمسی', {'از': '${jalali(now).y}/1/1', 'تا': shamsi(now)});
    if (v == null || !mounted) return;
    final end = fromShamsi(v[1]);
    final s = l.statement(id, fromShamsi(v[0]), DateTime(end.year, end.month, end.day, 23, 59, 59, 999));
    const names = {'invoice': 'فاکتور', 'payment': 'دریافت/پرداخت', 'apply': 'تسویه از پیش‌دریافت', 'void': 'ابطال', 'reversal': 'برگشت سند', 'cheque': 'ثبت چک', 'cheque_cleared': 'وصول چک', 'cheque_bounced': 'برگشت چک', 'cheque_endorsed': 'واگذاری چک'};
    final entry = await pick<int>(context, 'اول دوره: ${money(s.opening)}\nپایان: ${money(s.closing)}\n(مثبت = بدهکار)', {
      for (final r in s.rows)
        r['id'] as int: '${shamsi(DateTime.parse(r['at'] as String).toLocal())} ${names[r['kind']]}\n'
            'بدهکار ${money(r['debit'] as int)} | بستانکار ${money(r['credit'] as int)}\nمانده ${money(r['balance'] as int)}',
    });
    if (entry == null || role != 'admin' || !mounted) return;
    if (await pick(context, 'این سند برگشت بخورد؟', {true: 'بله', false: 'خیر'}) == true) l.reverse(entry);
  }

  Future<void> backup() async {
    final path = '${(await getTemporaryDirectory()).path}/backup-${DateTime.now().millisecondsSinceEpoch}.db';
    l.backup(path);
    external = true;
    try {
      await Share.shareXFiles([XFile(path), XFile('$path.sha256')]);
    } finally { external = false; }
  }

  Future<void> restore() async {
    external = true;
    final List<XFile> files;
    try {
      files = await openFiles();
    } finally { external = false; }
    if (files.isEmpty) return;
    if (files.length != 2) throw StateError('هر دو فایل db و sha256 را انتخاب کنید');
    final path = '${(await getTemporaryDirectory()).path}/restore.db';
    for (final f in files) {
      File(f.name.endsWith('.sha256') ? '$path.sha256' : path).writeAsBytesSync(await f.readAsBytes());
    }
    Ledger.verify(path);
    l.db.dispose();
    try {
      Ledger.restore(path, dbPath);
    } finally {
      l = Ledger(dbPath, '-')..initUsers();
      loadUnit();
    }
    if (bioFile.existsSync()) bioFile.deleteSync();
    role = null;
  }

  @override
  Widget build(BuildContext context) {
    if (role == null) {
      return Scaffold(body: Container(
          decoration: const BoxDecoration(gradient: brand),
          alignment: Alignment.center, padding: const EdgeInsets.all(28),
          child: Card(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircleAvatar(radius: 46, backgroundColor: blue, child: Icon(Icons.water_drop, size: 52, color: Colors.white)),
            const SizedBox(height: 16),
            const Text('حسابداری و مدیریت فروش', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 28),
            FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: blue, foregroundColor: Colors.white),
                onPressed: () => run(signIn), icon: const Icon(Icons.lock_open), label: const Text('ورود با رمز')),
            if (bioFile.existsSync()) ...[
              const SizedBox(height: 16),
              IconButton(iconSize: 64, color: teal, tooltip: 'ورود با اثر انگشت',
                  icon: const Icon(Icons.fingerprint),
                  onPressed: () => run(() async { role = await bioLogin(); tab = 0; })),
              const Text('ورود با اثر انگشت'),
            ],
          ])))));
    }
    final List<Widget> body = switch (tab) {
      0 => dashboard(),
      1 => [
          button('محصول جدید', () => editForm(context, 'product', null)),
          searchBox(),
          for (final r in rows('SELECT * FROM product'))
            if (found(l.details('product', r['id'] as int).values))
              tile(3, Icons.water_drop, '${r['name']}',
                  'موجودی ${(r['qty'] as int) / 1000} ${l.details('product', r['id'] as int)['unit'] ?? ''}',
                  picture: photo('product', r['id'] as int),
                  onTap: () => run(() => productMenu(r['id'] as int))),
        ],
      2 => [
          button('شخص جدید', () => editForm(context, 'party', null)),
          searchBox(),
          for (final r in rows('SELECT * FROM party'))
            if (found(l.details('party', r['id'] as int).values))
              tile(1, Icons.person, '${r['name']}',
                  '${l.details('party', r['id'] as int)['phone'] ?? ''}  مانده ${money(l.balance(r['id'] as int))}',
                  picture: photo('party', r['id'] as int),
                  onTap: () => run(() => partyMenu(r['id'] as int))),
        ],
      3 => [
          button('فاکتور جدید', newInvoice),
          searchBox(),
          for (final r in rows('SELECT d.*,p.name FROM doc d JOIN party p ON p.id=d.party_id ORDER BY d.id DESC'))
            if (found([r['id'], r['name'], shamsi(DateTime.parse(r['at'] as String).toLocal())]))
            Card(child: ListTile(
                leading: CircleAvatar(
                    backgroundColor: r['void'] == 1 ? Colors.grey : palette[r['sale'] == 1 ? 4 : 5],
                    child: Icon(r['sale'] == 1 ? Icons.sell : Icons.shopping_cart, color: Colors.white)),
                title: Text('${r['id']} - ${r['sale'] == 1 ? 'فروش' : 'خرید'} - ${r['name']}'),
                subtitle: Text('${shamsi(DateTime.parse(r['at'] as String).toLocal())} | ${money(r['total'] as int)}'),
                trailing: Text(r['void'] == 1 ? 'باطل' : 'مانده ${money(l.remaining(r['id'] as int))}'),
                onTap: r['void'] == 1 ? null : () => run(() => invoiceMenu(r['id'] as int)))),
        ],
      _ => [
          if (role != 'seller') button('پرداخت هزینه تولید (مواد اولیه)', () async {
            final v = await ask(context, 'هزینه تولید از صندوق', {'مبلغ': ''});
            if (v != null) l.productionCost(number(v[0]));
          }),
          if (role != 'seller') button('ثبت هزینه', () => newExpense(context)),
          if (role != 'seller') button('هزینه‌ها و رسیدها', () => expenses(context)),
          if (role == 'admin') button('تاریخچه تغییرات', () => history(context)),
          if (role != 'seller') button('گزارش‌ها و خروجی Excel', () => openReports(context)),
          if (role != 'seller') button('صندوق و بانک', () async {
            final k = await pick(context, 'عملیات', {
              (3000, 1000): 'واریز سرمایه', (1000, 3100): 'برداشت مالک',
              (1000, 1010): 'واریز صندوق به بانک', (1010, 1000): 'برداشت بانک به صندوق',
              (4200, 1000): 'درآمد متفرقه', (1010, 6100): 'کارمزد بانکی',
            });
            if (k == null || !mounted) return;
            final v = await ask(context, 'مبلغ ($unitName)', {'مبلغ': ''});
            if (v != null) l.transfer(k.$1, k.$2, number(v[0]));
          }),
          if (role == 'admin') button('واحد پول: $unitName (تغییر)', () async {
            l.db.execute("INSERT OR REPLACE INTO setting VALUES('unit',?)", [unit == 1 ? '10' : '1']);
            loadUnit();
          }),
          if (role != 'seller') button('چک‌ها', () => cheques(context)),
          if (role == 'admin') ...[
            button('مشخصات فروشنده', () => companyForm(context)),
            button('کاربر جدید', () async {
              final r = await pick(context, 'نقش', {'accountant': 'حسابدار', 'seller': 'فروشنده', 'admin': 'مدیر'});
              if (r == null || !mounted) return;
              final v = await ask(context, 'کاربر', {'نام کاربری': '', 'PIN': ''});
              if (v != null) l.addUser(v[0], latin(v[1]), r);
            }),
            button('پشتیبان‌گیری', backup),
            button('بازیابی (جایگزین همه اطلاعات)', restore),
          ],
          button(bioFile.existsSync() ? 'غیرفعال کردن اثر انگشت' : 'فعال‌سازی ورود با اثر انگشت', toggleBio),
          button('خروج', () async => role = null),
        ],
    };
    return Scaffold(
      appBar: AppBar(
          foregroundColor: Colors.white, centerTitle: true,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(24))),
          flexibleSpace: Container(decoration: const BoxDecoration(gradient: brand,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)))),
          title: Text('${l.user} | ${shamsi(DateTime.now())}', style: const TextStyle(fontSize: 17))),
      body: AnimatedSwitcher(duration: const Duration(milliseconds: 250),
          child: ListView(key: ValueKey(tab), padding: const EdgeInsets.all(12), children: body)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() { tab = i; query = ''; }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'داشبورد'),
          NavigationDestination(icon: Icon(Icons.inventory), label: 'کالا'),
          NavigationDestination(icon: Icon(Icons.people), label: 'اشخاص'),
          NavigationDestination(icon: Icon(Icons.receipt), label: 'فاکتور'),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'بیشتر'),
        ],
      ),
    );
  }
}
